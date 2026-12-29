--!strict
-- Tiny typed signal. Each handler runs in its own thread, so one error or yield does not block the rest.

export type Connection = { Disconnect: (self: Connection) -> () }
export type Signal<T...> = {
	Connect: (self: Signal<T...>, handler: (T...) -> ()) -> Connection,
	Fire: (self: Signal<T...>, T...) -> (),
	Destroy: (self: Signal<T...>) -> (),
}

local Signal = {}

function Signal.new<T...>(): Signal<T...>
	local handlers: { [Connection]: (T...) -> () } = {}
	local order: { Connection } = {}
	local signal = {}

	function signal.Connect(_self: Signal<T...>, handler: (T...) -> ()): Connection
		local connection: Connection = {
			Disconnect = function(self: Connection)
				handlers[self] = nil
				local index = table.find(order, self)
				if index then
					table.remove(order, index)
				end
			end,
		}
		handlers[connection] = handler
		table.insert(order, connection)
		return connection
	end

	function signal.Fire(_self: Signal<T...>, ...: T...)
		-- Copy: handlers may connect or disconnect while firing.
		for _, connection in table.clone(order) do
			local handler = handlers[connection]
			if handler then
				task.spawn(handler, ...)
			end
		end
	end

	function signal.Destroy(_self: Signal<T...>)
		table.clear(handlers)
		table.clear(order)
	end

	return signal :: any
end

return Signal
