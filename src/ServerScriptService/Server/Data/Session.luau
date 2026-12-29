--!strict
-- One player's load, save and session lock over an injected store. No Roblox services,
-- so tools/test_data.luau runs it with a fake store and a fake clock.
--
-- Stored record: { profile, lock = { owner, at }? }. A server may only write while the record
-- carries its own lock, so an old server can never overwrite newer data, and a session that
-- was not loaded can never write at all.

export type Transform = (raw: any, ...any) -> (any, { number }?)
export type Store = { update: (key: string, transform: Transform) -> any } -- may yield, may error
export type Settings = {
	AutosaveInterval: number,
	LockRefresh: number,
	FailedSaveDelay: number,
	RetryAttempts: number,
	RetryDelay: number,
	RetryMaxDelay: number,
	LockExpiry: number,
	LockAttempts: number,
	LockRetryDelay: number,
}
export type Options = {
	key: string,
	userId: number,
	owner: string,
	store: Store,
	settings: Settings,
	clean: (any) -> any, -- returns a fresh valid profile
	tooNew: ((any) -> boolean)?, -- true for saved data this build must not load
	now: () -> number,
	wait: (number) -> (),
}
-- idle -> loading -> ready -> closing -> closed; "failed": not loaded; "lost": another server took over.
export type Status = "idle" | "loading" | "ready" | "closing" | "closed" | "failed" | "lost"
export type Session = {
	options: Options,
	status: Status,
	profile: any,
	reason: string,
	cancelled: boolean, -- stops further load attempts
	revision: number,
	savedRevision: number,
	savedAt: number,
	retryAt: number,
	saving: boolean,
}

local POLL = 0.1

local Session = {}

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, item in value do
		result[key] = copy(item)
	end
	return result
end
Session.copy = copy

-- Same behaviour as a data store, but it only lives as long as the server.
function Session.memoryStore(): Store
	local records: { [string]: any } = {}
	return {
		update = function(key: string, transform: Transform): any
			local value = transform(copy(records[key]))
			if value ~= nil then
				records[key] = copy(value)
			end
			return value
		end,
	}
end

function Session.new(options: Options): Session
	return {
		options = options,
		status = "idle",
		profile = nil,
		reason = "",
		cancelled = false,
		revision = 0,
		savedRevision = 0,
		savedAt = 0,
		retryAt = 0,
		saving = false,
	}
end

local function backoff(settings: Settings, failures: number): number
	return math.min(settings.RetryDelay * 2 ^ (failures - 1), settings.RetryMaxDelay)
end

local function heldByOther(s: Session, record: any): boolean
	local lock = record.lock
	if type(lock) ~= "table" or type(lock.at) ~= "number" or lock.owner == s.options.owner then
		return false
	end
	return math.abs(s.options.now() - lock.at) < s.options.settings.LockExpiry
end

local function newLock(s: Session): any
	return { owner = s.options.owner, at = s.options.now() }
end

-- Claims the lock and reads the profile. Yields. False means: this session can never save.
function Session.load(s: Session): boolean
	local options, settings = s.options, s.options.settings
	assert(s.status == "idle", "a session loads once")
	s.status = "loading"
	local failures, blocks = 0, 0
	while true do
		local profile: any = nil
		local newer = false
		local ok, err = pcall(options.store.update, options.key, function(raw: any): (any, { number }?)
			-- May run several times for one call; the last run counts.
			profile = nil
			newer = false
			local record = if type(raw) == "table" then raw else {}
			if heldByOther(s, record) then
				return nil
			end
			if options.tooNew and options.tooNew(record.profile) then
				newer = true
				return nil
			end
			profile = options.clean(record.profile)
			return { profile = copy(profile), lock = newLock(s) }, { options.userId }
		end)
		if ok and profile then
			s.profile = profile
			s.savedAt = options.now()
			s.status = "ready"
			return true
		end
		if ok and newer then
			-- Trying again cannot help, and writing would destroy the newer data.
			s.reason = "saved by a newer version"
			break
		end
		local delay
		if ok then
			blocks += 1
			s.reason = "locked by another server"
			delay = settings.LockRetryDelay
		else
			failures += 1
			s.reason = tostring(err)
			delay = backoff(settings, failures)
		end
		if s.cancelled or failures >= settings.RetryAttempts or blocks >= settings.LockAttempts then
			break
		end
		options.wait(delay)
		if s.cancelled then
			break
		end
	end
	s.status = "failed"
	return false
end

function Session.markDirty(s: Session)
	s.revision += 1
end

function Session.isDirty(s: Session): boolean
	return s.revision ~= s.savedRevision
end

-- Unsaved changes go out every AutosaveInterval; without changes only the lock is refreshed.
function Session.shouldSave(s: Session): boolean
	local now, settings = s.options.now(), s.options.settings
	if s.status ~= "ready" or s.saving or now < s.retryAt then
		return false
	end
	return now - s.savedAt >= (if Session.isDirty(s) then settings.AutosaveInterval else settings.LockRefresh)
end

local function write(s: Session, release: boolean): boolean
	local options, settings = s.options, s.options.settings
	for attempt = 1, settings.RetryAttempts do
		local revision = s.revision
		local written = false
		local ok, err = pcall(options.store.update, options.key, function(raw: any): (any, { number }?)
			written = false
			local lock = if type(raw) == "table" then raw.lock else nil
			if type(lock) ~= "table" or lock.owner ~= options.owner then
				return nil
			end
			written = true
			revision = s.revision
			return { profile = options.clean(s.profile), lock = if release then nil else newLock(s) }, { options.userId }
		end)
		if ok and written then
			s.savedRevision = revision
			s.savedAt = options.now()
			return true
		elseif ok then
			s.reason = "lock lost to another server"
			s.status = "lost"
			return false
		end
		s.reason = tostring(err)
		-- An autosave gives way to the final save.
		if attempt == settings.RetryAttempts or (not release and s.status ~= "ready") then
			break
		end
		options.wait(backoff(settings, attempt))
	end
	s.retryAt = options.now() + settings.FailedSaveDelay
	return false
end

local function save(s: Session, release: boolean): boolean
	while s.saving do
		s.options.wait(POLL)
	end
	if s.status ~= (if release then "closing" else "ready") then
		return false
	end
	s.saving = true
	local ok, result = pcall(write, s, release)
	s.saving = false
	if not ok then
		s.reason = tostring(result)
	end
	return ok and result
end

-- Writes the profile and keeps the lock. Yields.
function Session.save(s: Session): boolean
	return save(s, false)
end

-- Final save: writes the profile and gives the lock back. Yields.
-- The profile takes no changes from the first moment on. After a failure it is usable again.
function Session.close(s: Session): boolean
	if s.status ~= "ready" then
		return false
	end
	s.status = "closing"
	local ok = save(s, true)
	if s.status == "closing" then
		s.status = if ok then "closed" else "ready"
	end
	return ok
end

return Session
