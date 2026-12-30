# 와르르 타워 설계 계약서

경로 담당, 치수, 상태 복제, 리모트, 모듈 API의 기준 문서다. 설계는 `PLAN.md`가 기준이고, 이 문서는 파트 사이의 약속만 적는다.
여기 적힌 이름과 모양을 바꾸려면 리드에게 먼저 알린다. 자기 담당 경로 밖은 고치지 않는다.

## 1. 경로와 담당

| 경로 (Studio) | 담당 | 내용 |
|---|---|---|
| `ReplicatedStorage.Shared.Config` | 리드 | 수치 전부 |
| `ReplicatedStorage.Shared.Net` | 리드 | 리모트 만들기와 찾기 |
| `ReplicatedStorage.Shared.Reach` | B | 이동기 도달 범위 계산 (순수 로직) |
| `ReplicatedStorage.Shared.Abilities.*` | A | 이동기 정의 |
| `ReplicatedStorage.Shared.Themes` | E | 테마 색과 재질 표 (M2) |
| `ServerScriptService.Server.Main` | 리드 | 서비스 부팅 |
| `ServerScriptService.Server.Services.Movement` | A | 캐릭터에 이동기 붙이기, 충돌 그룹 |
| `ServerScriptService.Server.Services.Tower` | B | 탑 조립, 무너뜨리기, 위치 질의 |
| `ServerScriptService.Server.Tower.*` (`Sections`, `Validator`, `Builder`, `Planner`) | B | 구간 생성과 검증 |
| `ServerScriptService.Server.Services.Round` | C | 라운드 진행, 층 통과 판정, 유령 |
| `ServerScriptService.Server.Services.Reward` | C | 코인 계산과 지급 (M1은 메모리) |
| `ServerScriptService.Server.Services.Debug` | C | 테스트 훅 |
| `ServerScriptService.Server.Round.*` | C | 라운드 규칙의 순수 로직 (무너짐 일정, 보상 계산, 순위) |
| `StarterPlayer.StarterPlayerScripts.Client.Main` | 리드 | 컨트롤러 부팅 |
| `...Client.Controllers.Movement` | A | 이동기 효과, 입력 버튼 |
| `...Client.Controllers.Obstacles` | B | 움직이는 장애물 계산, 위험물 닿음 처리 |
| `...Client.Controllers.HUD`와 그 아래 모듈, `...Client.Controllers.Profile` | I1, I2 (M3) | HUD와 창. M1의 임시 표시 `TempHud`는 M3에서 지웠다 |
| `...Client.Controllers.Arrival`, `GhostLook`, `Quake`, `Finale` | 리드 | 옮겨진 층의 첫 발판으로 카메라 돌리기, 유령의 푸른빛, 무너지기 3초 전 흔들림, 정상 종의 흔들림과 반짝이. 보이는 것만 바꾸고 판정은 없다 |
| `...Client.Controllers.Guide`, `SeeThrough` | 리드 | 다음에 밟을 발판 하나를 금색으로 빛내기(`Step` 순서, 몸이 있는 층 기준, 끝나면 도착판과 나가는 디딤돌), 그 발판 위에 뜨는 화살표(화면 밖이면 몸 둘레를 돌며 방향을 가리킨다, `PlayerGui.WT_Guide.Pointer`), 카메라와 몸 사이에 온 도장대·가판대·종 기둥·발판을 흐리게 하기. 보이는 것만 바꾼다 |
| `...Server.Tower.Steps` | 리드 | `Steps.order(layout)`: 발판을 오르는 순서대로 1, 2, 3...으로 센다. 순수 계산 |
| `Workspace.Lobby` | 리드(M1 임시), E(M4) | 광장 |
| `Workspace.Tower` | B가 실행 중에 만든다 | 탑 |

`Shared.Abilities`는 ModuleScript 하나다. 표에 없는 새 모듈이 필요하면 자기 담당 폴더 안에 만들고 보고에 적는다.

로컬 사본은 `src/` 아래에 인스턴스 경로대로 둔다 (예: `src/ReplicatedStorage/Shared/Reach.luau`). 확장자로 종류를 나타낸다: ModuleScript는 `.luau`, Script는 `.server.luau`, LocalScript는 `.client.luau`. 폴더는 Folder다.

**Studio와 `src/`를 맞추는 방법** (스크립트를 두 번 타이핑하지 않으려는 것이다)

| 종류 | 먼저 쓰는 곳 | 옮기는 방법 |
|---|---|---|
| 순수 로직 (Roblox API 없음. `Reach`, `Abilities`, 구간, 검증기, 계획기, 라운드 규칙) | 로컬 `src/`. Lune 테스트(`tools/`)를 통과시킨다 | `multi_edit`로 Studio에 만든다 (새 스크립트는 `className`과 빈 `old_string`). 뒤에 고칠 때는 로컬과 Studio에 같은 수정을 한다 |
| 그 밖 (서비스, 컨트롤러, 조립기) | Studio (`multi_edit`) | 내보내기로 `src/`에 받는다. 손으로 다시 쓰지 않는다 |

내보내기 (Studio → `src/`, 출력 토큰이 들지 않는다):
1. `tools/studio_export.luau`의 내용을 `execute_luau`(Edit)로 돌린다. `"<runId> <개수>"`가 돌아온다. 스크립트 내용은 Studio 로그 파일에 찍힌다.
2. `node tools/pull.js <runId>`를 돌린다. 로그에서 읽어 `src/`에 쓴다. 로컬에만 있는 파일은 `not in Studio`로, Studio와 다르면서 커밋 안 된 로컬 수정이 있는 파일은 충돌로 알려 주고 덮어쓰지 않는다 (`--dry`는 보고만, `--force`는 덮어쓰기).
3. 순수 로직을 Studio에 넣은 뒤에도 1~2를 돌려 `same`인지 본다. 다르면 옮기다 틀린 것이다.

내보내기는 자기 담당 파일만 보지 않고 관리 경로 전체를 받는다. 다른 파트의 파일이 바뀌었다고 나와도 되돌리거나 고치지 않는다. 커밋은 리드가 한다.

## 2. 탑의 좌표와 치수

- 탑 원점 `Config.Tower.Origin`: 1층 바닥 윗면의 중심 (월드 좌표).
- 층 수 8, 층 높이 40, 층 바닥 48×48. 층 `n`의 바닥 윗면 높이는 `Origin.Y + (n-1)*40`.
- **층 로컬 좌표**: 바닥 윗면 중심이 원점, +Y가 위. `x`, `z`는 -24~24, `y`는 0~40.
- 층 `n`의 월드 변환: `CFrame.new(Origin + Vector3.new(0, (n-1)*40, 0)) * CFrame.Angles(0, ((n-1) % 2) * math.pi, 0)`. 짝수 층은 180도 돌아 있어서 아래층의 도착점 위에 위층의 입구가 온다.
- 층 로컬 좌표에서 고정된 것 (조립기가 만든다. 구간 생성기는 만들지 않는다):

| 이름 | 위치 (로컬) | 크기 | 설명 |
|---|---|---|---|
| 바닥판 `Plate` | 윗면 y=0, 두께 2 | 48×2×48 | 2층부터는 입구 구멍이 뚫려 있다 |
| 입구 구멍 | 중심 (-18, 0, -18) | 12×12 | 아래층 도착 발판 바로 위 |
| 시작 발판 `StartPad` | 윗면 중심 (-18, 0, -4) | 10×0.4×10 | 다시 나오는 자리. 캐릭터는 이 위 3스터드에 놓는다 |
| 도착 발판 `GoalPlatform` | 윗면 중심 (18, 30, 18) | 12×1×12 | 위층 입구 구멍의 10스터드 아래. 구멍 바로 밑이라 이 위에서만 머리 위가 뚫려 있다 |
| 통과 판정 `GoalPad` | 도착 발판 윗면부터 위층 바닥까지 | 12×10×12, 안 보임, 충돌 없음 | 이 상자 안에 들어오면 층 통과 |
| 오름 기둥 `ExitStep` | 중심 (14, 32.5, 14). 도착 발판의 탑 안쪽 모서리 | 4×5×4 (윗면 y=35) | 도착 발판 → 기둥 → 구멍을 지나 위층 바닥. 위층 시작 발판 쪽으로 붙어 있다 |

- 머리 높이: 위층 바닥판 밑면이 y=38이다. 캐릭터 키를 5로 잡으면 구멍 밑(x 12~24, z 12~24)이 아닌 곳에서는 발이 y=33까지만 올라간다. 도착 발판이 y=30인 이유다 (2026-12-29에 34에서 30으로 고쳤다).
- 구간 생성기가 쓸 수 있는 공간: `x`, `z` -24~24, `y` 0~38. 비워야 하는 곳: 입구 구멍 위 (x -24~-12, z -24~-12, y 0~8), 도착 발판 위 (x 12~24, z 12~24, y 31~40). 오름 기둥은 고정물이라 구간의 마지막 hop이 기둥을 지나가면 안 된다.
- 정상: 8층 위 (y = Origin.Y + 320)에 구멍 뚫린 판과 종. `SummitPad`(12×6×12, 안 보임, 정상 판 윗면에서 위로 0~6을 차지한다. 중심은 로컬 (0, 3, 0))에 닿으면 완등.
- 1층은 광장 바닥과 같은 높이라 옆에서 걸어 들어온다. 라운드 시작 전에는 `Gate`(반투명 벽)가 1층 둘레를 막는다.

## 3. 설정 (`Shared.Config`)

수치는 여기에만 둔다. 다른 모듈에 숫자를 박지 않는다. 아래는 처음 정한 값의 요약이고, 지금 값과 전체 항목은 `src/ReplicatedStorage/Shared/Config.luau`가 기준이다 (`Tower.GoalLocal`은 (18, 30, 18)로 바뀌었고 `GoalPadHeight`, `ExitStepLocal`, `ExitStepSize`, `CharacterHeight` 등이 더해졌다).

```lua
Config.Move = {
	Speed = 20, JumpHeight = 7.2, Gravity = 196.2,
	DoubleJumpHeight = 6,
	DashDistance = 18, DashTime = 0.2, DashCooldown = 1.5,
	WallKickHorizontal = 12, WallKickVertical = 7,
}
Config.Tower = {
	Origin = Vector3.new(0, 0.5, 0), Floors = 8, FloorHeight = 40, FloorSize = 48,
	TierByFloor = {1, 1, 1, 2, 2, 2, 3, 3},
	FirstFloorTag = "basic",       -- floor 1 is always a plain-jump section
	MaxPartsPerFloor = 200,
}
Config.Validate = {
	MaxUse = 0.92,                  -- a hop may use at most this share of max reach
	TierUse = { {0.50, 0.65}, {0.62, 0.78}, {0.75, 0.88} },  -- target share per tier
}
Config.Round = {
	Intermission = 20, Ending = 6, MinPlayers = 1,
	FirstCollapse = 70, CollapseInterval = 38, CollapseWarn = 10,
	FinishSpeedup = 0.9, MinInterval = 22,
	CollapseEnabled = true,
	GhostDrop = 0.6, SummitStay = 7,
}
Config.Reward = {
	FloorBase = 10, FloorStep = 2, Finish = 100, Place = {50, 30, 20}, GhostFactor = 0.5,
	TakePart = 20, TryHeight = 6,
}
Config.AntiCheat = { MinFloorSeconds = 3 }
```

## 4. 상태 복제와 리모트

상태는 속성으로 복제한다. 늦게 들어온 사람도 그대로 읽는다. 시각은 전부 `workspace:GetServerTimeNow()` 기준이다.

**`ReplicatedStorage.Round` (Folder)의 속성** (C가 쓴다)

| 속성 | 형 | 뜻 |
|---|---|---|
| `Phase` | string | `"Intermission"`, `"Active"`, `"Ending"` |
| `RoundId` | number | 라운드마다 1씩 는다 |
| `PhaseEndsAt` | number | 지금 단계가 끝나는 시각. Active에서는 마지막 층이 무너지는 예정 시각 |
| `Seed` | number | 이 탑의 난수 씨앗 |
| `Collapsed` | number | 무너진 가장 높은 층 (0이면 없음) |
| `WarnFloor` | number | 곧 무너질 층 (0이면 없음) |
| `NextCollapseAt` | number | 다음 무너짐 시각 (없으면 0) |
| `Finishers` | number | 완등한 사람 수 |

**플레이어의 속성** (C가 쓴다)

| 속성 | 형 | 뜻 |
|---|---|---|
| `WT_Floor` | number | 이번 라운드에 통과한 층 수 (0~8) |
| `WT_Current` | number | 지금 도전 중인 층 (1~9, 9는 정상만 남음) |
| `WT_InTower` | boolean | 이번 판에 탑에 들어간 뒤 true. HUD가 메뉴와 창을 숨기는 기준 |
| `WT_Ghost` | boolean | 유령 여부 |
| `WT_Place` | number | 완등 순위 (0이면 미완등) |
| `WT_RoundCoins` | number | 이번 라운드에 받은 코인 (합계) |
| `WT_RoundBonus` | number | 그중 배수로 더 받은 몫 (M1은 늘 0) |
| `WT_Coins` | number | 가진 코인 (M1은 접속 중에만 유지) |
| `WT_FxTrail`, `WT_FxDash`, `WT_FxLand`, `WT_FxBell` | string | 장착한 치장 id (빈 글자는 기본). M3에서 상점이 쓴다. 이름만 잡아 둔다 |

**탑 인스턴스의 속성** (B가 쓴다)
- `Workspace.Tower.Floor<n>`: `Index`, `SectionId`, `Tier`, `State` (`"Ready"`, `"Warn"`, `"Collapsed"`), `First` (Vector3, 첫 발판의 월드 위치. 클라이언트가 카메라를 이쪽으로 돌린다).
- 층 안의 발판 파트: `Step` (오르는 순서, 1부터 빠짐없이). 벽과 고정판(시작, 도착, 디딤돌)에는 없다. `Guide`가 읽는다.
- 움직이는 파트: `K_Type` (`"mover"`, `"spinner"`, `"vanish"`), `K_Base` (CFrame), `K_Offset` (Vector3), `K_Axis` (Vector3), `K_Period`, `K_Phase`, `K_On`. 계산식은 5.4절.
- 위험물 파트: `Hazard = true`. 튕김 발판: `Bounce = <높이>`.

**리모트** (`ReplicatedStorage.Net` 아래, `Shared.Net`이 서버에서 만든다)

| 이름 | 방향 | 인자 | 뜻 |
|---|---|---|---|
| `FloorCleared` | 서버→클라 | `floor: number, coins: number` | 층 통과 연출용 |
| `Notice` | 서버→클라 | `code: string, a: any?, b: any?` | `"RoundStart"`, `"Warn"`(a=층), `"Collapse"`(a=층), `"Ghost"`, `"Finish"`(a=순위, 유령은 0), `"Speedup"`(a=새 간격 초, b=처음 간격 대비 배율), `"Arrive"`(a=층, 0은 광장. 서버가 그 층 시작 발판이나 광장으로 옮긴 직후). `"Warn"`, `"Collapse"`, `"Speedup"`은 탑 안에 있는 사람에게만 보여 준다 |
| `RoundResult` | 서버→클라 | `rows: {{userId, name, floor, place, coins, bonus, ghost, summit}}` | 결과 표. `floor`는 통과한 층의 개수(층 번호가 아니다. 유령은 무너진 층을 건너뛴다), `summit`은 정상에 닿았는지(유령 포함), `coins`는 합계, `bonus`는 배수로 더 받은 몫. 자기 줄이 없으면(탑에 안 들어간 사람) 클라이언트는 결과 창을 열지 않는다 |
| `HazardHit` | 클라→서버 | 없음 | 위험물에 닿아 클라이언트가 자기 캐릭터를 층 시작 발판으로 이미 옮겼다는 알림 (통계용). 0.5초에 1회 제한. M2부터 쓴다 |

클라이언트가 보내는 값으로 보상이나 층을 정하지 않는다.

## 5. 모듈 API

### 5.1 `Shared.Reach` (순수 로직, Roblox API 없음)
```lua
Reach.jumpVelocity(height: number, gravity: number): number
Reach.airTime(v0: number, dy: number, gravity: number): number?   -- nil if dy is too high
Reach.maxDistance(kind: string, dy: number, move): number          -- max horizontal reach
Reach.maxRise(kind: string, move): number                          -- max height gain
Reach.use(hop, move): number                                       -- share of max reach (>1 means impossible)
```
`kind`: `"walk"`, `"jump"`, `"double"`, `"dash"`, `"dashjump"`, `"doubledash"`, `"wall"`, `"bounce"`.
- `jump`: 속도 × 체공 시간. `double`: 두 번째 점프를 가장 유리한 때 쓴 값. `dash`: 바닥 대시 뒤 낙하까지. `dashjump`: 점프 + 공중 대시(대시 중에는 높이를 잃지 않는다). `doubledash`: 이단 점프 + 공중 대시. `wall`: 벽 차기 한 번(수평 `WallKickHorizontal`, 상승 `WallKickVertical`). `bounce`: 튕김 발판(`hop.power` 높이).
- 실측값과 다르면 `Config.Move`를 고친다. 식을 고치지 않는다.
- `maxDistance`와 `maxRise`는 마지막에 선택 인자 `power`를 받는다 (`bounce`용).
- `maxDistance`와 `use`는 선택 인자 `room`(머리 위 여유 높이)을 받는다. 주면 천장에 닿는 점프를 짧게 계산한다 (닿으면 수직 속도 0으로 본다). 안 주면 천장이 없는 값이다.
- `walk`는 이어진 바닥을 걷는 것이다. 거리 제한이 없고 오르막은 안 된다. 한 발판 위에서 가로지르는 거리가 5를 넘으면 `walk` hop을 넣는다 (hop 연결 한도가 6이다).

### 5.2 구간 생성기 `Server.Tower.Sections.<Id>` (순수 로직)
```lua
return {
	Id = "SteppingStones",
	Tag = "basic",                 -- "basic" | "double" | "dash" | "wall" | "mixed"
	layout = function(ctx): Layout
}
```
```lua
ctx = {
	rng = <NextNumber(min, max), NextInteger(min, max)>,
	tier = 1,                                -- 1..3
	start = Vector3.new(-18, 0, -4),          -- StartPad top center
	goal = Vector3.new(18, 30, 18),           -- GoalPlatform top center
	move = Config.Move, validate = Config.Validate,
}
Layout = { elements = {Element}, hops = {Hop} }
Element = {
	kind = "platform",             -- "platform" | "wall" | "hazard" | "bouncer"
	shape = "box",                 -- "box" | "cylinder"
	pos = Vector3, rot = Vector3 (degrees, optional), size = Vector3,
	kinetic = nil | {type="mover", offset=Vector3, period=number, phase=number}
	              | {type="spinner", axis=Vector3, period=number, phase=number}
	              | {type="vanish", period=number, on=number, phase=number},
	power = number?,               -- bouncer only
	wallId = number?,              -- wall only: parts of one wall share a number (1..)
}
Hop = { from = Vector3, to = Vector3, kind = "jump", power = number? }
```
- 좌표는 층 로컬. `hops`는 시작 발판에서 도착 발판까지 끊기지 않고 이어져야 한다 (앞 hop의 `to`와 다음 hop의 `from`이 같은 발판 위).
- 생성기는 인스턴스를 만들지 않는다. `Vector3`와 `ctx.rng`만 쓴다 (Lune에서 돌아가야 한다).
- 요소 수는 층당 파트 예산(200)의 절반 이하로 잡는다.
- `cylinder`는 세워진 원기둥이고 `size = (지름, 높이, 지름)`이다. `Builder`가 Roblox 원기둥 방향(X축)에 맞게 돌려 놓는다.

### 5.3 `Server.Tower.Validator`, `Planner`, `Builder`
```lua
Validator.check(layout, ctx): (boolean, {string})   -- bounds, keep-out zones, hop chain, Reach.use <= MaxUse
Planner.plan(seed: number): {{sectionId: string, tier: number, seed: number}}   -- 8 entries, no repeats, floor 1 is "basic"
Builder.build(layout, floorModel: Model, floorCFrame: CFrame, theme): ()        -- turns elements into parts
```
`Validator`와 `Planner`는 순수 로직이다. `Builder`만 인스턴스를 만든다. 검증을 못 넘은 구간은 씨앗을 바꿔 5번까지 다시 뽑고, 그래도 안 되면 그 층은 `SteppingStones`로 바꾼다.

### 5.4 `Server.Services.Tower`
```lua
Tower.build(seed: number): ()              -- builds Workspace.Tower with Gate closed
Tower.openGate(): ()
Tower.setWarn(n: number): ()               -- sets State="Warn"
Tower.collapse(n: number): ()              -- sets State="Collapsed", removes the floor after the effect
Tower.clear(): ()
Tower.startCFrame(n: number): CFrame       -- where to place a character on floor n (n=9: summit)
Tower.floorAt(pos: Vector3): number        -- 0 if outside or below, 9 on the summit
Tower.inGoal(n: number, pos: Vector3): boolean   -- pos is inside floor n's GoalPad box
Tower.inSummit(pos: Vector3): boolean
```
통과 판정은 `Touched`가 아니라 서버가 캐릭터 위치를 보고 한다 (5.5절). `GoalPad`와 `SummitPad`는 위치와 크기를 알려 주는 표식일 뿐이다.
움직이는 파트의 위치 (서버와 클라이언트가 같은 식을 쓴다. `t = workspace:GetServerTimeNow()`):
- `K_Base`와 `K_Offset`은 월드 기준이고 `K_Axis`는 `K_Base` 기준이다.
- 층 모델에는 `Attempts`(생성 재시도 횟수)와 `State` 속성이 있다. 무너진 층은 빈 모델과 `State`만 남는다.
- `mover`: `K_Base + K_Offset * (0.5 - 0.5*cos(2π*(t/K_Period + K_Phase)))`
- `spinner`: `K_Base * CFrame.fromAxisAngle(K_Axis, 2π*(t/K_Period + K_Phase))`
- `vanish`: `((t/K_Period + K_Phase) % 1) < K_On`이면 있음, 아니면 없음 (투명, 충돌 없음)

누가 계산하는지(서버, 클라이언트)는 9절의 결정에 따른다.

### 5.5 `Server.Services.Round`
```lua
Round.start(): ()                           -- runs the loop forever
Round.snapshot(): {phase, roundId, collapsed, players = {[userId] = {floor, current, ghost, place, coins}}}
Round.forcePhase(phase: string): ()         -- debug only
```
규칙:
- 단계 순서: `Intermission`(탑을 조립하고 문을 닫아 둔다) → `Active`(문 열림) → `Ending`(결과) → 모두 광장으로 → 반복.
- 위치 검사: 서버가 0.1초마다 모든 캐릭터의 루트 위치를 본다. 클라이언트의 통과 신고는 받지 않는다. 위치가 NaN이거나 탑에서 터무니없이 멀면 무시한다.
- 층 통과: 위치가 `Tower.inGoal(WT_Current, pos)`이고 이 층에 들어선 지 `MinFloorSeconds`가 지났을 때만 인정한다. 인정하면 `WT_Floor`, `WT_Current`를 올리고 코인을 준다. 한 번에 한 층만 오른다.
- 떨어짐: 캐릭터 루트가 도전 중인 층 바닥판 윗면보다 `FallMargin`(12스터드) 넘게 아래로 가면 그 층의 `startCFrame`으로 옮긴다. 아래층 도착 발판에 서 있으면 루트가 약 7 아래라 걸리지 않는다 (통과 판정 직후와, 구멍으로 도로 떨어져 도착 발판에 선 경우). 서버가 옮긴 직후 0.6초는 판정을 쉰다.
- 무너짐: `FirstCollapse` 뒤 1층, 그 뒤 `CollapseInterval`마다 한 층. `CollapseWarn`초 전에 `setWarn`. 누가 완등할 때마다 남은 간격에 `FinishSpeedup`을 곱한다 (최소 `MinInterval`).
- 유령: 층 `k`가 무너질 때 `WT_Current <= k`이고 완등하지 않은 사람은 `WT_Ghost = true`, `WT_Current = k+1`이 된다. 그중 **이번 라운드에 탑에 들어온 적이 있는 사람만** 그 층 시작 발판으로 옮긴다. 광장에 있는 사람은 옮기지 않는다 (상점을 보거나 쉬는 사람을 끌고 가지 않는다). 첫 무너짐 뒤에 접속한 사람도 유령이고 광장에 그대로 둔다.
- 무너질 때의 이동: 탑 안에 있던 사람은 `GhostDrop`(0.6초) 동안 바닥과 함께 떨어진 뒤 다음 층으로 옮긴다. 그동안 위치 판정을 쉰다. `"Ghost"` 알림은 옮길 때 보낸다.
- 늦은 입장: 1층이 무너진 뒤에는 걸어 들어갈 입구가 없다. 탑에 들어온 적이 없는 사람이 1층이 있던 자리(탑 바닥 48×48, 바닥에서 높이 `FloorHeight`까지)에 들어서면 `Tower.startCFrame(WT_Current)`로 올려 보내고 들어온 것으로 친다.
- 완등: `Tower.inSummit(pos)`이고 `WT_Current == 9`일 때. 유령이 아니면 `WT_Place`를 매기고 보상을 준다. 유령은 알림만 준다.
- 완등자가 나오면 진행 중인 무너짐 간격도 줄인다. 이미 경고한 층은 그대로 두고, 경고 10초는 늘 남긴다.
- "모두 완등"은 이번 라운드에 탑에 들어온 접속자만 센다. 정상에 닿은 유령도 끝난 것으로 본다. 봇은 세지 않는다.
- 같은 라운드에 나갔다 다시 들어오면 진행을 이어 간다 (보상 중복 방지). 나간 사람은 결과 표와 종료 조건에서 빠진다.
- 광고나 로딩 중인 사람은 `Player.Presence`가 Connected가 된 뒤 참가한다.
- 서버가 캐릭터를 옮길 때 `RequestStreamAroundAsync`를 부르지만 기다리지 않는다.
- 끝: 8층이 무너졌거나, 탑에 들어온 접속자가 모두 정상에 닿고 `SummitStay`(7초)가 지났을 때. 종과 경치를 볼 시간이다.
- 참가 코인: 끝날 때 접속해 있고 한 번이라도 층 바닥에서 `TryHeight`(6스터드) 넘게 올라간 사람에게 `TakePart`(20)를 준다. 사유는 `"part"`이고 배수가 붙는다. 결과 단계 명령보다 먼저 보내서 결과 표의 코인에 들어간다.
- 캐릭터가 다시 생기면(리셋) Active 중에는 도전 중인 층의 시작 발판으로 옮긴다.

### 5.6 `Server.Services.Reward`
```lua
Reward.floor(player, n: number, ghost: boolean): number      -- returns coins granted
Reward.finish(player, place: number): number
Reward.part(player): (number, number)                        -- taking part; total, bonus part
Reward.resetRound(player): ()
Reward.grant(player, base: number, reason: string): (number, number)   -- total granted, bonus part
Reward.multiplier(player): number                            -- product of all sources; 1 in M1
Reward.addMultiplierSource(name: string, fn: (Player) -> number): ()   -- passes, VIP, events plug in here (M3)
```
- 코인은 `Reward.grant`에서만 더한다 (10절). `floor`와 `finish`도 안에서 `grant`를 부른다. `reason`은 `"floor"`, `"finish"`, `"place"`, `"attendance"`, `"purchase"`, `"debug"` 중 하나다.
- 배수는 `grant` 안에서만 곱한다. 기본 코인과 배수로 더 받은 코인을 따로 센다 (`WT_RoundCoins`는 합계, `WT_RoundBonus`는 더 받은 몫).
- 쓰는 쪽(`Reward.spend`)은 M3에서 더한다.

## 6. 이동기

**방식: Humanoid 기반으로 직접 구현한다. Character Controller Library는 쓰지 않는다.** 이유는 9절.

- 기본 이동: `Server.Services.Movement`가 캐릭터가 생길 때 `Humanoid.WalkSpeed = Config.Move.Speed`, `UseJumpPower = false`, `JumpHeight = Config.Move.JumpHeight`로 맞춘다. `StarterPlayer`의 같은 값도 맞춘다. 플레이어끼리 부딪치지 않게 충돌 그룹 `Players`를 만들어 자기끼리 충돌을 끈다.
- 이동기는 `Client.Controllers.Movement`가 **자기 캐릭터에만** 돌린다. 서버는 이동기를 돌리지 않고 층 단위로만 검사한다 (5.5절).
- 수치와 속도 계산은 `Shared.Abilities` (순수 로직)에 둔다:
```lua
Abilities.doubleJumpVelocity(move): number     -- sqrt(2 * g * DoubleJumpHeight)
Abilities.dashSpeed(move): number              -- DashDistance / DashTime
Abilities.wallKickVelocity(move): (number, number)   -- horizontal speed, vertical speed
```
- 규칙:

| 이동기 | 시작 조건 | 동작 |
|---|---|---|
| 이단 점프 | 공중에서 점프 입력, 이번 체공에 아직 안 씀, 벽 차기 조건이 아님 | 수평 속도는 두고 수직 속도를 `doubleJumpVelocity`로 바꾼다. 착지하면 충전 |
| 대시 | 대시 입력, 재사용 대기 끝남, 공중이면 이번 체공에 `AirDashes`회까지 | `DashTime` 동안 수평 속도 `dashSpeed`, 수직 속도 0을 유지한다. 끝나면 수평 속도를 `Speed`로 줄인다. 방향은 이동 입력, 없으면 바라보는 방향. 대기는 시작부터 `DashCooldown` |
| 벽 차기 | 공중에서 점프 입력, 몸 중심이나 발 높이에서 `WallReach` 안에 `WallId` 속성이 있는 수직면이 있고 그 번호가 직전에 찬 벽과 다름 | 벽 법선 쪽 수평 속도와 위쪽 수직 속도를 `wallKickVelocity`로 준다. 0.15초 동안 벽 쪽 입력을 무시한다. 착지하면 직전 벽 기억을 지운다 |

- 점프 입력 하나로 벽 차기와 이단 점프가 같이 나가지 않는다. 벽 차기 조건을 먼저 본다.
- 벽 차기의 벽 법선 쪽 속도는 0.15초 잠금 뒤에도 유지한다. 벽 쪽 입력, 충돌, 착지, 다른 이동기가 나오면 끝난다 (Humanoid의 공중 감속으로 12스터드에 못 미치는 것을 막는다).
- 대시 중에 누른 점프는 대시가 끝날 때 처리한다.
- `Fired`의 `direction`: `Denied`는 바라보는 방향, `Land`는 위쪽이다.
- **Humanoid 입력은 `PreSimulation` 이후에 쓰면 무시된다** (2026-12-29 플레이 실측: `Humanoid.Jump = true`와 `Humanoid:Move`는 `RenderStepped`나 `PreAnimation`에서만 먹는다). 코드로 땅 점프를 시킬 때는 `Humanoid:ChangeState(Jumping)`을 쓴다. 속도 쓰기와 상태 바꾸기는 언제든 먹는다. 이 Studio 판에서는 `PlayerScripts`에 `PlayerModule`이 없다 (기본 조작을 `GetControls()`로 끌 수 없다).
- 벽: `Builder`가 `kind = "wall"` 요소에 `WallId`(숫자, 요소의 `wallId`)를 단다. 한 벽이 여러 파트면 같은 번호다.
- 입력은 Input Action System으로 받는다. 대시는 `InputAction` 하나에 키보드 왼쪽 Shift, 패드 X, 자체 터치 버튼(44px 이상, `UIButton`) 바인딩을 둔다. 점프는 내장 점프 입력을 읽는다. 정확한 방법은 A가 `rbx-input-action-system` 스킬을 열어 정한다.
- 바깥에 알리는 것 (효과, 소리, HUD가 쓴다):
```lua
Movement.Fired: Signal (name: "DoubleJump" | "Dash" | "DashEnd" | "WallKick" | "Land" | "Denied", info: {position: Vector3, direction: Vector3?, reason: string?})
Movement.dashReadyAt(): number        -- os.clock() time when dash is ready again
Movement.canDash(): boolean           -- false while cooling down or when the air dash is used up
Movement.canAirJump(): boolean        -- false on the ground or when the air jump is used up
Movement.setEnabled(on: boolean): ()  -- used during round transitions
```
- `"Denied"`는 쓸 수 없을 때 눌렀다는 신호다 (`reason`: `"cooldown"`, `"air"`, `"disabled"`). HUD가 버튼을 흔들거나 소리를 낼 때 쓴다. 충전 상태는 늘 화면에 보여야 한다 (영상 메모: 충전 표시가 없으면 처음 하는 사람이 오래 헷갈린다).
- 다른 플레이어의 이동기 효과를 보여 주는 것은 M2에서 정한다 (M1은 자기 것만).

## 7. 테스트 훅

`ServerStorage.WT_Debug` (BindableFunction, Studio에서만 만든다). 플레이 중 서버에서 `:Invoke(op, a, b)`.

| op | 인자 | 하는 일 |
|---|---|---|
| `"state"` | 없음 | `Round.snapshot()`을 돌려준다 |
| `"phase"` | `"Active"` 등 | 그 단계로 바로 넘긴다 |
| `"clear"` | `userId, n` | 그 플레이어가 층 `n`의 통과 발판에 닿은 것처럼 한다 (규칙 검사는 그대로) |
| `"tp"` | `userId, n` | 층 `n`의 시작 발판으로 옮긴다 |
| `"collapse"` | 없음 | 다음 층을 바로 무너뜨린다 |
| `"collapseOn"` | `boolean` | 무너짐 켜고 끄기 |
| `"plan"` | `{sectionId...}` | 다음 탑의 구간을 지정한다. `Tower.setPlan(ids)`가 아직 없어 M1에서는 `ok=false`다 (M2에서 더한다) |
| `"seed"` | `number` | 다음 탑의 씨앗을 지정한다 |
| `"bot"` | `n` | 층을 차례로 통과하는 가짜 플레이어 기록 `n`개를 넣는다 (결과 표 확인용) |
| `"fast"` | `boolean` | 층당 최소 시간을 이 세션에서 0으로 한다 (다른 규칙은 그대로). 테스트가 끝나면 `false`로 되돌린다 |

치트성 op를 쓴 뒤에는 끈다. 사용자가 보는 화면에서 켜져 있으면 먼저 알린다.

## 8. 코드 규칙

- 파일 첫 줄 `--!strict`. 주석은 짧은 영어, 화면 글자는 한국어.
- `task.*`만 쓴다. Roblox API 호출은 `pcall`로 감싼다. `_G`, `shared` 금지. 연결은 정리한다. 매 프레임 도는 곳에서 테이블을 새로 만들지 않는다.
- 서비스 모듈은 `init()`과 `start()`를 가진다. `Server.Main`이 전부 `init`한 뒤 `start`한다. 서로 `require`해도 되지만 `init` 안에서 다른 서비스의 함수를 부르지 않는다.
- 옛 API 대신 권장 API를 쓴다 (`docs/research/server-authority.md`의 표).
- 스크립트를 쓸 때마다 문법 검사를 한다. 순수 로직은 Lune 테스트(`tools/`)를 같이 쓴다.

## 10. 수익화 연결 (파트를 만들기 전에 본다)

설계는 `PLAN.md` 8절이다. 파는 것은 겉모습과 코인뿐이고, 이동 능력·부활·층 건너뛰기는 팔지 않는다. 구매 유도는 팝업으로 띄우지 않고, 오르는 중에는 구매 글자를 보이지 않는다. 실제 상품은 사용자 동의 뒤에 만든다. 그 전에는 상품 id가 0이고 로벅스 칸은 화면에 나오지 않는다.

| 파트 | 지금 잡아 둘 자리와 훅 |
|---|---|
| A 이동 | `Movement.Fired`가 위치와 방향을 준다. 효과 파트는 `WT_Fx*` 속성의 치장 id로 겉모습을 고른다. 능력 수치는 치장이나 상품에 따라 바뀌지 않는다 |
| B 탑 | `Builder`의 `theme` 인자로 계절·행사 테마를 갈아 끼운다. 정상의 종은 친 사람의 `WT_FxBell`을 쓸 자리다 |
| C 라운드·보상 | 코인은 `Reward.grant` 한곳에서만 더하고 배수는 거기서만 곱한다. 결과 행에 `coins`와 `bonus`를 나눠 담는다 (결과 창의 "2배였다면" 한 줄이 쓴다) |
| C 데이터 (M3) | 저장 스키마: 코인, 가진 치장, 장착, 처리한 영수증 id. 상품 표 `Shared.Defs.Products` (`id = 0`이면 꺼짐). `ProcessReceipt`는 같은 영수증을 두 번 주지 않는다 |
| D UI (M3) | 상점 탭(꼬리, 대시, 착지, 종소리, 묶음·패스), 결과 창 맨 아래 한 줄, 코인 표시. 코인은 위 가운데 띠 안에 둔다 (임시 HUD도 같은 자리). 오른쪽 위는 Roblox 플레이어 목록 자리라 쓰지 않는다 |
| E 광장 (M4) | 탑 입구로 가는 길 옆 상점 가판대와 입어 보기 자리. 임시 광장에서는 그 자리를 비워 둔다 |

## 11. M2 분담과 추가 약속

| 파트 | 가진 경로 (여기만 고친다) |
|---|---|
| D 구간 | `Server.Tower.Sections.*`, `Tower.Validator`, `Tower.Path`, `Tower.Planner`, `Tower.SectionList`, `Shared.Reach`, `tools/test_tower.luau`, `Config.Sections`, `Config.Validate` |
| E 장애물 | `Server.Tower.Builder`, `Server.Services.Tower`, `Server.Services.Hazard`(새로), `Client.Controllers.Obstacles`, `Shared.TowerGeometry`(새로), `Config.Obstacles` |
| F 효과·테마 | `Server.Tower.Themes`(새로), `Server.Services.Effects`(새로), `Client.Controllers.Effects`(새로), `Config.Effects` |

- `Config`의 다른 표, `Net`, `Main`, 남의 경로는 고치지 않는다. `Main`의 순서 표와 `Net`의 `AbilityFx`는 리드가 이미 넣었다.
- 구간 14종 (PLAN 5.3): 기존 4종에 회전 막대 `SpinBars`, 사라지는 발판 `VanishPads`, 움직이는 발판 `MovingPads`, 좁은 다리와 쓸어가는 봉 `SweepBridge`, 긴 틈 `LongGap`, 닫히는 문 `ClosingDoors`, 레이저 사이 `LaserLane`, 지그재그 벽 `ZigzagWalls`, 튕김 발판 연쇄 `BounceChain`, 세 이동기 종합 `Medley`를 더한다. 요소 형식은 5.2절 그대로다 (`kind`, `kinetic`, `power`, `wallId`).
- 움직임 계산은 5.4절의 식 하나를 서버 검증기(D)와 클라이언트(E)가 같이 쓴다. 식은 `Shared.TowerGeometry`에 순수 함수로 둔다: `TowerGeometry.floorCFrame(n)`, `startCFrame(n)`, `kineticCFrame(type, base, offset, axis, period, phase, on, t)`, `vanishOn(period, on, phase, t)`. E가 만들고 D의 Lune 테스트도 이것을 부른다 (D는 E가 만들기 전까지 같은 식을 테스트 안에 두고, 리드가 합칠 때 하나로 맞춘다).
- 태그 (`CollectionService`): 움직이는 파트 `WT_Kinetic`, 위험물 `WT_Hazard`, 튕김 발판 `WT_Bounce`. 속성은 4절 그대로 (`K_*`, `Hazard`, `Bounce`). 스트리밍으로 파트가 들어오고 나가도 클라이언트가 태그 신호로 따라간다.
- 움직이는 발판 위의 캐릭터는 같이 실려 가야 한다. 클라이언트가 고정 파트의 CFrame을 쓰면서 그 순간 속도(`AssemblyLinearVelocity`, 회전은 `AssemblyAngularVelocity`)도 써 준다. 플레이에서 리드가 확인한다.
- 위험물: 클라이언트가 자기 캐릭터만 검사해서 닿으면 `WT_Current` 층의 시작 발판으로 바로 옮기고 `HazardHit`를 보낸다. 서버(`Services.Hazard`)는 0.5초에 1회로 제한해 세기만 한다.
- `Tower.setPlan(ids: {string}?)`: 다음 `build`의 1층부터 구간 id를 지정한다 (`nil`이면 해제). 테스트 훅 `"plan"`이 쓴다.
- 테마: `Themes.count(): number`, `Themes.pick(seed): number`, `Themes.get(index, floor): Theme`(`Builder`의 `Theme` 형식 그대로), `Themes.lighting(index): {[string]: any}`(Lighting 속성 표). `Services.Tower`가 `build` 때 고르고 `Round` 폴더 속성 `Theme`(number)에 적는다. `Themes`가 없으면 지금 기본 색을 쓴다.
- 남의 이동기 효과: 클라이언트가 자기 `Movement.Fired`를 `AbilityFx:FireServer(name, position, direction?)`로 보낸다. 서버(`Services.Effects`)는 이름, 간격, 위치(보낸 사람 캐릭터에서 20스터드 안)를 확인하고 다른 사람에게만 `FireClient(userId, name, position, direction)`로 돌린다. 겉모습은 받는 쪽이 보낸 사람의 `WT_Fx*` 속성으로 고른다 (빈 글자는 기본).

### 11.1 M2에서 확정한 것 (2026-12-29, 리드 확인)

- 층 모델 속성: `Index`, `SectionId`, `Tier`, `Attempts`, `State`(`"Ready"`, `"Warn"`, `"Collapsed"`).
- `Tower.setPlan`으로 준 계획은 `nil`을 줄 때까지 다음 탑에도 계속 적용된다. 없는 id는 경고를 남기고 원래 계획을 쓴다.
- `Shared.TowerGeometry`에 더 있는 함수: `floorIndex(y)`, `cycle(period, phase, t)`, `moverOffset(offset, period, phase, t)`, `moverVelocity(...)`, `spinnerVelocity(base, axis, period)`, `vanishLeft(period, on, phase, t)`. 움직임 식은 이 모듈에만 둔다.
- 구간 생성기 (5.2 추가): 움직이는 발판 위의 hop 좌표는 offset 0 위치 기준이다. 구간 모듈은 `Moving` 필드로 움직임이 있는지 알린다. 한 구간 안의 주기는 가장 긴 주기를 나누어떨어지게 잡는다. 위험물은 수직으로만 세우고 봉은 Y축 회전만 한다. 모든 구간의 첫 발판은 폭 8 이상이다 (`Chimney`의 벽 차기 바닥판은 예외).
- 검증기 (5.3 추가): `Validator.timing(layout, ctx)`는 가장 짧은 통과 창(초)과 문제 목록을 돌려준다. `Config.Validate.MinWindow`보다 짧으면 `check`가 실패한다.
- 위험물: 서버가 세는 플레이어 속성 `WT_Hits`(라운드가 바뀌면 0). 숫자만 세고 판정에는 쓰지 않는다.
- `Client.Controllers.Obstacles`: `Obstacles.Hit`(원래 위치, 층), `Obstacles.Bounced`(발판, 높이) 신호, `Obstacles.count()`는 `{kinetic, hazard, bouncer}`.
- 테마: `Themes.name(index)`가 더 있다. 라운드 속성 `Theme`은 1~3이고 0은 조립기 기본색이다.
- 효과 모양: 플레이어 속성 `WT_FxTrail`(이단 점프·벽 차기), `WT_FxDash`, `WT_FxLand`의 값이 `Effects.Styles`의 id다 (`default`, `soda_pop`, `gold_leaf`). 빈 값과 모르는 id는 기본 모양이다. 모양은 색·굵기·가루만 바꾸고 크기와 시간은 `Config.Effects`가 정한다.
- 테스트 훅 (Studio 전용, 클라이언트): `Players.LocalPlayer.WT_ObstacleDebug:Invoke(op)`의 op는 `"state"`, `"carry"`, `"spin"`, `"hazard"`, `"bounce"`, `"vanish"`. `WT_FxDebug:Invoke(op, value)`의 op는 `"state"`, `"play"`(효과 이름), `"style"`(id), `"burst"`(개수).
- 로컬 테스트: `lune run tools/test_tower.luau <구간 id>`로 구간 하나씩 돌린다 (`none`은 구간을 뺀 나머지). 한 번에 전부 돌리면 20분쯤 걸린다. `tools/test_geometry.luau`, `tools/test_themes.luau`가 새로 있다.

## 12. M3 분담과 추가 약속 (성장·저장·상점·UI)

설계는 `PLAN.md` 5.5절, 7.3절, 7.5절, 8절이다. 리드가 미리 넣은 것: `Net`의 리모트 6개, `Server.Main`과 `Client.Main`의 시작 순서, `Config`의 빈 표 4개(`Data`, `Progress`, `Shop`, `Ui`), 폴더 `Shared.Defs`와 `Server.Data`, 테스트 하네스의 전역 몇 개.

| 파트 | 가진 경로 (여기만 고친다) |
|---|---|
| G 저장·성장 | `Server.Data.{Schema, Session, AttendanceMath, LevelMath}`(순수 로직), `Server.Services.{Data, Reward, Progress, Attendance}`, `Shared.Defs.{Levels, Attendance}`, `Config.Data`, `Config.Progress`, `tools/test_data.luau` |
| H 상점·상품 | `Shared.Defs.{Cosmetics, Products}`, `Server.Data.{ShopRules, Receipts}`(순수 로직), `Server.Services.{Shop, Purchase, Nameplate}`, `Client.Controllers.Effects.Styles`(치장 모양 줄 추가), `Config.Shop`, `tools/test_shop.luau` |
| I UI | `Client.Controllers.Profile`, `Client.Controllers.HUD`와 그 아래 전부, `Config.Ui`, `docs/ui/` |
| 리드 | `Config`의 다른 표, `Net`, `Main` 둘, `Services.Debug`(새 op는 리드가 각 서비스의 `debug` 표에 연결한다), `Client.Controllers.TempHud`(HUD가 되면 순서 표에서 뺀다) |

### 12.1 저장 데이터 (스키마 버전 1)

```lua
type Profile = {
	version: number,                 -- 1
	coins: number,
	xp: number,
	owned: { [string]: boolean },    -- cosmetic id -> true
	equipped: { trail: string, dash: string, land: string, bell: string }, -- "" is the default look
	title: string,                   -- equipped title id, "" for none
	titles: { [string]: boolean },   -- earned title ids
	stats: { rounds: number, floors: number, finishes: number, wins: number, cleanFinishes: number, hits: number },
	weekly: { week: number, floors: number },
	attendance: { day: number, lastDay: number },   -- day: stamps taken in this 7-day cycle; lastDay: UTC day number of the last stamp
	taught: boolean,                                -- the lesson is over, done or skipped (15.5)
	settings: { sensitivity: number, sound: number, music: number, reduceFx: boolean },
	receipts: { string },            -- last purchase ids that were granted, newest last, capped
}
```

- 키는 `"User_" .. UserId`, 저장소 이름은 `Config.Data.StoreName`. `UpdateAsync`의 콜백은 두 번째 값으로 `{UserId}`를 돌려준다 (자동 삭제 요청 대응).
- 저장 래퍼: 재시도와 간격, 세션 잠금, 주기 저장, 나갈 때 저장, `BindToClose`. 순수 로직(`Server.Data.Session`)은 저장소를 인자로 받아 Lune에서 가짜 저장소로 시험한다.
- Studio에서 API 접근이 꺼져 있으면 메모리로 돈다. 그때 플레이어 속성 `WT_DataMode`는 `"memory"`, 아니면 `"store"`다. 메모리 모드에서도 테스트 훅의 다시 들어오기(`Data.debug.reload`)는 같은 서버 안에서 값이 유지돼야 한다.
- 불러오기가 실패하면 그 플레이어의 저장을 막는다 (빈 값으로 덮어쓰지 않는다). 속성 `WT_DataReady`가 true가 된 뒤에만 지급·구매·출석을 받는다.

### 12.2 서버 모듈 약속

```lua
-- Services.Data (G)
Data.get(player): Profile?                              -- nil until loaded
Data.update(player, fn: (Profile) -> ()): boolean       -- false when not loaded; marks dirty, sends ProfileSync
Data.Loaded: Signal (player, profile)
Data.Changed: Signal (player)
Data.debug.reload(player): boolean                      -- save, drop, load again (rejoin without leaving)
Data.debug.snapshot(player): Profile?

-- Services.Reward (G takes it over from M1; the M1 functions stay)
Reward.grant(player, base, reason): (number, number)   -- coins now live in the profile
Reward.spend(player, amount: number, reason: string): boolean
Reward.Granted: Signal (player, total: number, base: number, reason: string)

-- Services.Progress (G)
Progress.level(player): number
Progress.award(player, titleId: string): boolean       -- false when already earned
Progress.onRoundResult(...)                            -- G decides the arguments and wires it to Round's result

-- Services.Attendance (G)
Attendance.addBonusSource(name: string, fn: (Player) -> number): ()   -- VIP plugs in here (H)
Attendance.debug.setDayOffset(days: number): ()

-- Services.Purchase (H)
Purchase.enabled(key: string): boolean                 -- false while the product id is 0
Purchase.owns(player, passKey: string): boolean        -- cached; false while disabled
Purchase.debug.receipt(player, productKey: string, purchaseId: string): string   -- "granted" | "duplicate" | "notReady" | "unknown"
Purchase.debug.setOwned(player, passKey: string, owned: boolean): ()

-- Services.Shop (H)
Shop.debug.buy(player, id: string): (boolean, string)
Shop.debug.equip(player, id: string): (boolean, string)
```

- 배수(`Reward.addMultiplierSource`)는 플레이 보상(`"floor"`, `"finish"`, `"place"`)에만 곱한다. `"attendance"`, `"purchase"`, `"debug"`에는 곱하지 않는다. 출석의 VIP 1.5배는 `Attendance.addBonusSource`로 따로 붙는다.
- 경험치는 플레이 보상으로 받은 기본 코인만큼 오른다 (`Reward.Granted`의 `base`). 산 코인과 출석 코인은 경험치가 아니다.
- 코인이 들어오고 나갈 때 `AnalyticsService:LogEconomyEvent`를 남긴다 (G, `Reward` 안에서). Studio에서 실패해도 게임은 계속 돈다.
- 구매: `MarketplaceService.ProcessReceipt`는 H만 건다. 프로필이 아직 없으면 `NotProcessedYet`을 돌려준다. 같은 `PurchaseId`는 한 번만 지급한다 (`profile.receipts`에 넣는 것과 코인 지급을 같은 `Data.update` 안에서 한다). 상품 id가 0이면 구매 창을 띄우는 코드는 아무 일도 하지 않는다.
- 서비스끼리는 `start` 이후에만 서로의 함수를 부른다. 상대 모듈이 없어도 자기 파트는 돌아야 한다 (`pcall(require)`로 받고 없으면 경고 한 줄).

### 12.3 클라이언트가 받는 상태

| 통로 | 내용 |
|---|---|
| 플레이어 속성 (서버가 쓴다) | `WT_Coins`, `WT_Level`, `WT_Xp`(이 레벨에서 쌓은 양), `WT_XpNext`(이 레벨에 필요한 양), `WT_Title`(장착한 칭호 id), `WT_FxTrail`, `WT_FxDash`, `WT_FxLand`, `WT_FxBell`(장착한 치장 id, 모두에게 복제), `WT_Vip`, `WT_DataReady`, `WT_DataMode` |
| `ProfileSync:FireClient(player, snapshot)` | 불러온 직후와 바뀔 때마다. `{ owned = {id...}, titles = {id...}, equipped = {trail, dash, land, bell}, title, attendance = {day, claimable: boolean, nextIn: number(초)}, settings = {...}, passes = {[key] = true}, stats = {...} }` |
| `Shop:FireServer(op, id)` | `op`: `"buy"`(치장 id), `"equip"`(치장 id), `"unequip"`(자리 이름), `"title"`(칭호 id, `""`는 해제). 가격과 소유는 서버가 표에서 본다 |
| `ShopResult:FireClient(player, op, id, ok, reason)` | `reason`: `"ok"`, `"coins"`(모자람), `"owned"`, `"notOwned"`, `"unknown"`, `"locked"`(패스 전용), `"busy"`(너무 빠름), `"notReady"` |
| `Attendance:FireServer()` | 오늘 도장 받기 |
| `AttendanceResult:FireClient(player, ok, day, coins, reason)` | `reason`: `"ok"`, `"already"`, `"notReady"` |
| `Settings:FireServer(key, value)` | `key`: `"sensitivity"`(0.2~3), `"sound"`(0~1), `"music"`(0~1), `"reduceFx"`(boolean). 서버가 범위를 자르고 저장한다 |

- 표(`Shared.Defs`)는 클라이언트도 읽는다. `Defs.Cosmetics`의 한 줄: `{ id, slot = "trail"|"dash"|"land"|"bell", name(한국어), price(코인) 또는 pass(패스 키), order }`. `Defs.Products`의 한 줄: `{ key, kind = "pass"|"product", id = 0, robux(예정가), name, coins? }`. `id`가 0인 상품과 그 상품에 딸린 치장은 화면에 나오지 않는다.
- 치장 id는 `Effects.Styles`의 id와 같다. 종소리(`bell`)는 M3에서는 사고 장착하는 것까지만 되고 소리는 M4에서 붙는다.
- 구매 창(`PromptGamePassPurchase`, `PromptProductPurchase`)은 플레이어가 상점의 로벅스 칸을 눌렀을 때 클라이언트가 직접 띄운다. 그 밖의 어디에서도 띄우지 않는다.

### 12.4 UI

- `Client.Controllers.Profile`: `ProfileSync`와 속성을 모아 `Profile.get()`, `Profile.Changed`(신호)로 내준다. 창들은 이것만 본다.
- `Client.Controllers.HUD`: 아래에 `UiKit`(버튼, 판, 탭, 카드, 막대, 알림), `Icons`(아이콘 함수), 그리고 창마다 모듈 하나. 전역 `UIScale` 하나, `ScreenInsets`로 안전 영역, 터치 버튼 44px 이상, 버튼 안내는 `UserInputService.PreferredInput`으로 고른다.
- 오르는 중(라운드가 `Active`이고 탑 안에 들어간 뒤)에는 상점·출석·설정 버튼과 구매 글자가 화면에 없다. 떠 있는 HUD는 화면의 10% 이하가 목표, 상한 15%.
- 효과 줄이기 설정은 `Effects` 컨트롤러가 플레이어 속성 `WT_ReduceFx`(클라이언트가 자기 것에 쓴다)를 읽어 남의 효과를 끈다. 입어 보기는 `WT_FxDebug`와 같은 길을 쓰는 `Effects.preview(name, styleId)`를 I가 `Effects` 주인(리드)에게 요청하면 리드가 넣는다.
- 큰 화면을 만들기 전에 HTML 목업 한 장(`docs/ui/mockup.html`)으로 세 화면 크기의 배치를 먼저 잡는다.

### 12.5 M3에서 확정한 것 (2026-12-29, 리드 확인)

- 하위 에이전트는 셸 명령(Lune, node, 내보내기)을 돌리지 않는다. 파일과 Studio 편집만 하고, 돌려야 할 명령을 보고에 적는다. 테스트 실행과 Studio 내보내기는 리드가 한다.
- 라운드 (리드): `Round.Ended` 신호가 판마다 한 번 결과 행(`RoundResult`와 같은 행)을 준다. 플레이어 속성 `WT_InTower`는 이번 판에 탑에 들어간 뒤 true다 (메뉴 숨김 기준).
- 효과 (리드): `Effects.preview(name, styleId): boolean`(입어 보기. 세 배 느리게, 발밑에 어두운 판을 깔고 보여 준다. 대시는 몸 앞을 가로지른다), 자기 플레이어 속성 `WT_ReduceFx`가 true면 남의 효과를 그리지 않는다.
- `Services.Data`에 더 있는 것: `Data.flush(player): boolean`(바로 저장, 기다린다), `Data.sync(player)`(`ProfileSync`만 다시 보낸다), `Data.Closed` 신호(마지막 저장 끝), `Data.today()`(UTC 날짜 번호). `Data.update`에 준 함수가 오류를 내면 프로필을 전부 되돌린다.
- `ProfileSync.passes`는 `Data`가 `Defs.Products`를 **배열**로 보고 `kind == "pass"`인 줄마다 `Purchase.owns(player, key)`를 물어 채운다. 패스 소유가 바뀌면 H가 `Data.sync(player)`를 부른다.
- `Reward.grant(player, base, reason, sku?)`: `sku`는 분석에 남는 상품 이름이다 (코인 묶음 이름). `Reward.spend`의 `reason`도 분석의 상품 이름으로 남으니 치장 id를 넣는다.
- `WT_RoundCoins`와 `WT_RoundBonus`는 플레이 보상(`floor`, `finish`, `place`)만 센다. 출석, 구매, 테스트 코인은 빠진다.
- `Progress.equipTitle`의 이유: `"ok"`, `"notReady"`, `"unknown"`, `"notOwned"`. 1등은 결과 표에 둘 이상 있을 때만 승리로 센다 (`Config.Progress.WinMinPlayers`).
- 레벨: n에서 n+1까지 `60 + 150 × (n − 1)` 경험치. 레벨 2는 누적 60, 레벨 10은 5,940, 상한은 50. 상한에서는 `WT_Xp`와 `WT_XpNext`가 0이다 (UI는 이것으로 최고 레벨을 안다).
- 출석: 60, 80, 100, 120, 140, 160, 240 (합 900). 레벨에 따라 고르게 늘어 레벨 50에서 2배. 하루를 걸러도 칸은 이어진다.
- 칭호 id: `first_finish`, `finish_10`, `clean_finish`, `wins_5`, `floors_100`, `stamps_7` (이름과 조건은 `Shared.Defs.Levels`).
- 저장소 이름: 실제 게임 `Profiles`, Studio에서 API 접근이 켜져 있을 때 `Profiles_Studio`. 불러오기에 실패하면 내보내지 않고 60초마다 다시 시도하며, 그동안 번 코인은 들고 있다가 넣는다.
- `Settings` 리모트는 초당 8회(한꺼번에 16회)를 넘으면 버린다. UI는 슬라이더를 놓을 때 한 번 보낸다.
- 테스트 훅 `WT_Debug`에 더한 op (인자는 `a, b, c`): `"profile", userId` / `"reload", userId`(저장하고 다시 불러오기) / `"grant", userId, n` / `"spend", userId, n` / `"day", n`(오늘을 n일 뒤로) / `"stamp", userId`(출석) / `"title", userId, id` / `"buy", userId, id` / `"equip", userId, id` / `"receipt", userId, 상품 키, 구매 id` / `"own", userId, 패스 키, boolean`. 날짜를 옮겼으면 끝나고 `"day", 0`으로 되돌린다.
- UI (I1, 리드가 플레이로 확인): `Client.Controllers.HUD`의 `HUD.open(name, arg?): boolean`, `HUD.close()`, `HUD.isOpen()`. 탑에 있는 동안(`WT_InTower`)에는 창이 열리지 않고, 열려 있던 창은 닫힌다. 결과 창만 예외다.
- 창 모듈: `HUD` 아래 ModuleScript가 `{ title, share, min, build(ctx), onOpen?(arg), onClose?() }`를 돌려주면 창으로 등록된다. `ctx`에는 `body, header, kit, icons, tokens, profile, setTitle, close, isOpen`이 있다. `Shop`과 `Attendance`는 메뉴 버튼이 저절로 생긴다. 부품 인자는 `docs/ui/uikit.md`.
- `Client.Controllers.Profile` (클라이언트 상태는 여기서만 읽는다): `get()`, `isSynced()`, `coins()`, `level()`(레벨, 경험치, 다음까지), `owns(id)`, `hasTitle(id)`, `hasPass(key)`, `stampIn()`(다음 출석까지 초), `canClaim()`, `cosmetics()`, `product(key)`(id가 0이면 nil), `nextCosmetic()`, `set(key, value)`(설정을 바로 적용하고 조금 뒤 한 번 보낸다). `Profile.Changed`는 `"sync"`, `"coins"`, `"level"`, `"settings"` 중 하나를 준다.
- UI 테스트 훅: `Players.LocalPlayer.WT_UiDebug:Invoke(op, value)`. op는 `"state"`, `"open"`, `"close"`, `"toast"`, `"result"`, `"cards"`, `"bounds"` (I2가 상점·출석용을 더한다).
- 충전 표시 `HUD.Charge`는 키보드와 패드에서만 보인다. 터치에서는 `DashButton`이 그 일을 한다.
- "마우스 감도"는 마우스에만 걸린다 (`MouseDeltaSensitivity`). 터치와 패드에서는 그 줄을 숨긴다.
- 상점·상품 (H, 리드가 플레이로 확인): `Purchase.status(player, key): boolean?`는 아직 모르면 nil이다. `Purchase.Changed` 신호는 `(player, key, owned)`를 준다. 패스 확인이 안 끝났거나 실패한 동안에는 그 패스의 치장이 보이지 않을 뿐 착용 기록은 남고, "없음"이 확인됐을 때만 벗긴다.
- 영수증: 구매 id와 코인을 한 번의 `Data.update`로 넣고, 저장(`Data.flush`)이 성공해야 `PurchaseGranted`를 준다. 이미 처리한 id도 저장이 성공해야 승인한다 (앞선 저장이 실패했을 수 있다). 진짜 영수증은 프로필을 최대 `Config.Shop.ReceiptWait`초 기다린다. 테스트 훅은 기다리지 않는다.
- `Shop` 리모트는 초당 4회(한꺼번에 6회)까지다. 넘치면 `busy`를 한 번만 답하고, 형식이 틀린 요청에는 답하지 않는다. UI는 답이 안 올 때를 대비해 4초 뒤 버튼을 다시 켠다.
- 패스 전용 치장을 패스 없이 사거나 착용하면 이유는 `locked`다. UI는 그 치장을 `owned`에 있거나 패스가 `passes`에 있으면 가진 것으로 본다.
- 치장 id (가격은 `Shared.Defs.Cosmetics`): 꼬리 `soda_pop, pudding, clover, rain, grape, cotton, night, aurora`, 대시 `pencil, lemon, jellyfish, gold_leaf, peacock`, 착지 `chalk, leaves, puddle, star_candy`, 종 `spoon_bell, door_bell, goose_bell`. 패스 전용: `vip_ribbon`, `moon_*` 4종, `firefly_*` 4종. 상품 키: `DoubleCoins, Vip, BundleMoon, BundleFirefly, CoinsSmall, CoinsMedium, CoinsLarge` (id 전부 0).
- 이름표 `WT_Nameplate`는 `HumanoidRootPart`에 붙고 본인에게는 숨긴다 (60스터드까지). 칭호가 없는 VIP에게는 "VIP"를 보여 준다.
- `Config`에 `Color3`를 넣지 않는다 (Lune 테스트가 못 읽는다). `Vector2`와 `Vector3`는 하네스에 있다.
- 창 (I2): 창 모듈은 `debug(op, value)`를 내줄 수 있고 `HUD.debug`가 op의 앞 글자(`shop`, `stamp`, `profile`)로 넘긴다. op: `shopTab, shopSelect, shopAction, shopTry, shopState, stamp, stampState, profileState`. `HUD.open("Shop", 탭 id)`로 탭을 골라 연다 (M4 가판대용). 내 정보 창은 메뉴의 네 번째 버튼으로 연다.
- 로벅스 가격은 `GetProductInfoAsync` 값만 화면에 쓴다. `Defs.Products`의 `robux`는 계획 값이라 화면에 쓰지 않는다. 상품 id가 전부 0이면 "특별" 탭, 로벅스 카드, VIP 문구가 만들어지지 않는다.
- 상단 띠는 화면 픽셀로 `Config.Ui.Strip.MaxHeight`(48)를 넘지 않는다. 큰 화면에서는 `Strip.fit(scale)`이 띠에만 줄이는 배율을 건다.
- 화면 방향은 `StarterGui.ScreenOrientation = LandscapeSensor`다.

## 13. M4 분담과 추가 약속 (광장·순위·소리·마감)

하위 에이전트는 셸 명령을 돌리지 않는다. 생성 도구(`generate_mesh` 등), 에셋 검색과 넣기(`search_asset`, `insert_asset`), 플레이, 저장도 리드가 한다. 에이전트는 파일과 Studio(Edit) 스크립트만 쓴다.

| 파트 | 맡는 경로 | 하는 일 |
|---|---|---|
| J 광장 | `Server.Services.Lobby`, `Server.Lobby.*`, `Client.Controllers.Plaza`, `Config.Lobby`, `tools/test_lobby.luau` | 광장을 코드로 짓는다: 출발 자리, 탑 입구 길, 연습 코스, 상점 가판대, 입어 보기 자리(진열 마네킹), 도장대, 순위판 자리 2개, 시상대 3개 |
| K 순위·초대 | `Server.Services.Leaderboard`, `Server.Data.BoardMath`, `Client.Controllers.Boards`, `HUD.Invite`(와 `HUD.Menu`, `HUD.Result`의 최소 수정), `Config.Boards`, `tools/test_boards.luau` | 순위 저장소 2개, `leaderstats`, 광장 순위판 그리기, 시상대, 친구 초대 버튼 |
| L 소리 | `Client.Controllers.Sound`, `Config.Sound`, `HUD.UiKit`의 누름 신호 한 줄 | Audio API로 이동기, 층 통과, 무너짐 경고, 완등 종, UI, 음악. 음량은 설정 값 |
| 리드 | `Net`, `Main` 둘, `Config`의 다른 표, `Services.Round`, `Services.Debug`, `Client.Controllers.Effects`, `ServerStorage.Templates`, 에셋 id 채우기 | 약속, 연결, 소품 생성, 소리 id, 플레이 테스트, 성능 수치, 코드 점검 처리 |

### 13.1 광장 (J)

- 광장은 서버가 시작할 때 `Workspace.Lobby` 아래에 코드로 짓는다. 이미 있는 `SpawnLocation`은 그대로 쓴다. 자리와 치수는 순수 모듈 `Server.Lobby.Layout`에서 나오고 Lune으로 검사한다.
- 예산: 광장 인스턴스 900개 이하, 광원 24개 이하. 탑이 서는 자리(48×48)와 그 위는 비운다.
- 눈에 띄는 소품(가판대, 도장대, 순위판 틀, 입구 문)은 `ServerStorage.Templates`에 같은 이름의 모델이 있으면 그것을 복제해 놓고, 없으면 임시 파트로 짓는다. 리드가 생성 도구로 만든 모델을 그 이름으로 넣는다: `Stall`, `StampStand`, `BoardFrame`, `Gate`.
- 클라이언트가 찾는 표시 (`CollectionService` 태그): `WT_Stall`(상점), `WT_StampStand`(출석), `WT_Display`(진열 마네킹 자리), `WT_Board`(속성 `Board` = `"finishes"` 또는 `"weekly"`), `WT_Pedestal`(속성 `Rank` 1~3). 가판대와 도장대에는 `ProximityPrompt`가 있고, `Client.Controllers.Plaza`가 누름을 받아 `HUD.open("Shop")`, `HUD.open("Attendance")`를 부른다.
- 진열 마네킹: 상점의 치장을 몇 초마다 바꿔 가며 그 효과를 보여 주고 이름과 가격을 적는다. 효과는 `Effects.playAt(name, styleId, position, direction)`(리드가 더한다)으로 그린다. 구매 글자나 구매 창은 없다. 가판대의 누름만 상점을 연다.
- 연습 코스: 길 옆에 세 구간(이단 점프 틈, 대시 틈, 벽 차기 굴뚝)을 20초 분량으로 둔다. 안 지나가도 탑에 갈 수 있다. 거리와 높이는 `Shared.Reach`로 닿는지 검사한다.

### 13.2 순위와 초대 (K)

- 저장소: `OrderedDataStore` `Board_Finishes`(값은 누적 완등 수)와 `Board_Weekly_<주 번호>`(값은 그 주에 통과한 층 수). 키는 `tostring(UserId)`다. Studio에 API 접근이 없으면 메모리로 돈다.
- 쓰기는 판이 끝날 때(`Round.Ended`) 참가자만, 그리고 나갈 때 한다. 읽기는 판마다 60초에 한 번 위에서 10명씩이다. 이름은 캐시한다.
- `Boards` 리모트 (서버 → 클라이언트): `{ finishes = { { userId, name, value } ... }, weekly = { ... }, week = n }`. 접속 때와 바뀔 때 보낸다.
- `leaderstats`: `완등`, `이번 주 층`. Roblox 플레이어 목록의 전체·친구 순위는 사용자가 게시한 뒤 Creator Hub에서 `Board_Finishes`를 등록해야 켜진다.
- 시상대(`WT_Pedestal`): 완등 순위 1~3등의 이름을 적고, 그 사람이 서버에 있으면 장착한 꼬리 효과를 가끔 보여 준다.
- 초대: 광장 메뉴와 결과 창의 "초대" 버튼이 `SocialService:PromptGameInvite`를 부른다. `CanSendGameInviteAsync`가 거짓이면 버튼을 만들지 않는다.

### 13.3 소리 (L)

- Audio API만 쓴다 (`AudioPlayer`, `Wire`, `AudioDeviceOutput`, `AudioEmitter`, `AudioListener`). `Sound` 인스턴스는 쓰지 않는다.
- `Shared.Defs.Sounds`는 리드가 쓴다 (2026-12-30에 바꿨다). `Sounds.rows`의 줄마다 `{ key, id, volume, kind = "sfx" | "music", speed?, loop? }`이고 `Sounds.get(key)`, `Sounds.bellKey(bellId)`가 있다. `id`가 0인 줄은 소리 없이 넘어간다. 소리는 이름과 설명만 보고 골랐고 아무도 들어 보지 못했다. 키: `double_jump, dash, wall_kick, hit, round_start, tick, floor_clear, warn, speedup, collapse, level_up, bell, bell_<종 치장 id>, ui_click, ui_open, error, buy, stamp, music_lobby, music_round`.
- 음량은 `Profile.get().settings.sound`와 `.music`에서 읽고 `Profile.Changed`의 `"settings"`, `"sync"`에 맞춘다.
- 완등 종: 리드가 더하는 `Bell` 리모트 (서버 → 모두, `(userId, bellId)`)가 오면 그 종 치장의 소리를 낸다. `bellId`가 빈 글자면 기본 종이다.
- 남의 이동기 소리는 `AbilityFx`가 올 때 그 자리에서 3D로 내고 동시에 8개를 넘기지 않는다. 자기 이동기 소리는 `Movement`의 신호를 듣는다.

### 13.4 M4에서 확정한 것 (2026-12-30, 리드 확인)

광장

- 광장은 `Workspace.Lobby.Plaza` 모델이다. 소품마다 속성 `Source`가 `"template"` 또는 `"parts"`다.
- 템플릿의 기준점은 바닥 가운데, 앞은 -Z다. `Stall`과 `StampStand`에는 `Prompt`, `BoardFrame`에는 `Face` 자식 파트가 있어야 하고, 없으면 경고하고 파트로 짓는다. 템플릿이 차지하는 크기는 `Config.Lobby.Templates`에 있다. 모델 크기를 바꾸면 같이 고친다.
- 프롬프트의 속성 `WT_Open`이 열 창 이름이다 (`Shop`, `Attendance`). `WT_Display`는 안 보이는 파트이고 속성 `Direction`이 마네킹이 보는 방향이다.
- 순위판 면은 13.4 × 10이고 Front 면에 그린다. 연습 굴뚝 벽의 `WallId`는 901, 902다.
- 서버가 시작할 때 `Baseplate`와 `SpawnLocation`은 색과 재질만 바뀐다. 위치는 그대로다.

순위

- Studio에서 API 접근이 켜져 있으면 저장소 이름 끝에 `_Studio`가 붙는다. `Workspace` 속성 `WT_BoardMode`는 `"store"` 또는 `"memory"`다.
- 저장은 더 높은 값만 남긴다. 입장할 때 0도 저장하지만 순위판에는 1 이상만 보인다.
- 테스트 훅: 서버 `WT_Debug`의 `boardSet(board, userId, value)`, `boardRefresh`, `boardSnapshot`. 클라이언트 `LocalPlayer.WT_BoardDebug`의 `boardState`, `inviteState`, `inviteForce`.

소리

- `Sound.play(key): boolean`. 인스턴스는 `SoundService.WT_Sound`에 시작할 때 한 번 만든다. 리스너만 `CurrentCamera` 아래 `WT_Listener`이고 상호작용 그룹은 `WT_Others`다.
- `UiKit.Pressed`: 키트의 켜진 버튼이 눌리면 온다.
- 종은 앞 종이 시작하고 `Config.Sound.BellHold`(0.6초) 안이면 버린다.
- `Config.Sound.Start[key]`는 파일 앞의 무음을 건너뛰는 초다. 에셋을 바꾸면 다시 재거나 지운다. `row.volume`은 1을 넘어도 된다.
- 테스트 훅 `LocalPlayer.WT_SoundDebug`: `state`, `play`, `bell`, `other`.
- 안 쓰는 키: `ui_open`(창 열림 신호가 없다), `tick`(맞는 이벤트가 없다), `hit`(id가 0이다).

판 규칙과 저장 (코드 점검 뒤 바꾼 것)

- 층 최소 시간은 난이도 단계별로 `Config.AntiCheat.MinFloorSeconds = { 5, 6, 7 }`초다. 정상은 마지막 골에서 1.5초 뒤부터 인정한다. 시간이 차기 전에 골에 닿으면 기억해 두었다가, 시간이 찼을 때 골 높이 이상에 있으면 통과로 친다. 봇은 이 시간을 보지 않는다.
- 위치 표본(0.1초) 사이의 이동을 예산 둘(옆, 위)로 본다. 초당 40씩 차고 한 번에 옆 30, 위 22까지 쓴다. 넘으면 "점프"로 세고 층 시간을 다시 잰다. 낙하는 제한이 없다.
- 세지 않는 것: 자기 층이나 아래 층의 출발 발판으로 간 것(위험물에 맞으면 클라이언트가 스스로 간다), 서버가 옮긴 뒤 1초, 리스폰 뒤 첫 표본.
- 한 판에 세 번째 점프부터는 그 층의 출발 발판으로 되돌린다. 앞의 두 번은 지연일 수 있어서 넘긴다.
- 한계: 허용 속도 안에서 나는 치트는 막지 못한다. 근본 대책인 Server Authority는 이동기를 다시 짜야 해서 하지 않았다.
- `Round.Ended`는 `(rows, participants)`를 준다. 줄은 접속 중이고 이번 판에 탑에 들어온 적 있는 사람이다 (나갔다 돌아와도 남는다). `participants`는 나간 사람까지 센 참가자 수이고 우승 조건(`WinMinPlayers`)에 쓴다.
- 테스트 훅 `fast`는 층 시간과 위치 검사를 둘 다 끈다. `state`의 플레이어 줄에 `strikes`가 있다. `tp`는 위치 검사에 걸리지 않는다.
- `Movement.Fired`의 `"Denied"` 정보에 `ability`(`"jump"` 또는 `"dash"`)가 있다. 게이지는 그 능력 것만 깜빡인다.
- 저장된 `version`이 이 빌드보다 높으면 불러오지 않고 쓰지도 않는다 (`Session` 옵션 `tooNew`, `Schema.isNewer`).
- 게임패스 소유 확인은 빠른 시도(`PassAttempts`) 뒤에도 `PassSlowRetry`(45초) 간격으로 그 플레이어가 있는 동안 계속한다.
- 남의 이동기 효과는 `Config.Effects.MaxDistance + Relay.Margin`보다 먼 플레이어에게는 서버가 보내지 않는다.

## 14. M5 외형 약속 (2026-12-30)

목표는 윤곽을 다양하게 하는 것이고 게임플레이는 그대로 둔다. 구간 배치(`Validator.Layout`의 요소), 발판 크기, 충돌 모양은 바꾸지 않는다. 탑 인스턴스 1,600개, 광장 900개 예산도 그대로다.

모델은 리드가 Blender로 만들어 한 파일로 올리고 `ServerStorage.Templates` 아래에 넣는다. 코드는 템플릿이 있으면 쓰고 없으면 지금의 파트로 짓는다 (경고 한 번).

| 자리 | 이름 | 약속 |
|---|---|---|
| `Templates.Tower` (Folder) | `Skin_Plank`, `Skin_Cookie`, `Skin_Cushion`, `Skin_Stone`, `Skin_Brick`, `Skin_Cake`, `Skin_Cloud`, `Skin_Drum` | 발판 껍데기. `MeshPart` 하나, `CollisionFidelity = Box`. 모양이 경계 상자 안에 다 들어 있고 윗면이 평평하다. 짓는 코드는 복제해서 `Size`를 요소 크기로 맞춘다. 그러면 충돌 상자가 지금의 `Part`와 같다. 색과 재질은 테마가 칠한다 |
| 같은 곳 | `Hazard_Spikes` | 상자 위험물의 껍데기. 약속은 발판 껍데기와 같다 |
| 같은 곳 | `Pad_Start`, `Pad_Goal`, `Pad_Step` | 시작 발판(10 × 0.4 × 10), 도착 발판(12 × 1 × 12), 오름 기둥(4 × 5 × 4)의 껍데기. 약속은 발판 껍데기와 같다 |
| 같은 곳 | `Post` | 층 모서리 기둥 한 토막 (2 × 10 × 2). 세로로 이어 붙인다 |
| 같은 곳 | `Belfry`, `Bell`, `GoalFlag` | 정상의 종탑과 종, 골 깃발. 충돌 없음. 기준점은 바닥 가운데 |
| 같은 곳 | `Prop_Spring`, `Prop_Bricks`, `Prop_Door`, `Prop_Emitter`, `Prop_Gear`, `Prop_Rocket`, `Prop_Blocks`, `Prop_Hourglass`, `Prop_Dice` | 구간 대표 소품. 충돌 없음, 닿기와 질의도 없음. 기준점은 바닥 가운데, 앞은 -Z. 만든 크기 그대로 쓴다 (높이 6~9) |
| `Templates` | `Lamp`, `Tree`, `Tree2`, `Fence`, `Pedestal`, `Balloons` | 광장 소품. M4 템플릿과 같은 약속 (모델, 기준점은 바닥 가운데, 앞은 -Z). `Lamp`는 `Post`와 `Bulb`(네온, 조명이 붙는다), `Tree`·`Tree2`는 `Trunk`와 `Crown`, `Balloons`는 `Balloon1`~`3`과 `Strings`, `Fence`(8 스터드 한 칸)와 `Pedestal`(4.2 × 3 × 4.2, 높이는 순위에 맞춰 줄인다)은 메시 하나 |

- 구간마다 껍데기 하나와 대표 소품 하나를 정한다 (`Server.Tower`의 순수 표). 이웃한 두 층이 같은 껍데기를 쓰지 않게 한다.
- 대표 소품은 길을 가리지 않는 자리(층 바깥 테두리 쪽)에 두고, 밖에서 봐도 그 층이 무슨 구간인지 윤곽으로 읽히게 한다.
- 원기둥과 공 모양 요소, 벽, 튕김 발판은 지금의 파트를 그대로 쓴다.
- 껍데기를 쓴 발판도 지금과 같은 이름, 태그, 속성을 갖는다. 무너짐 예고 색, 사라지는 발판, 움직이는 발판, 무너질 때 떨어지는 동작이 그대로 돌아야 한다.

넣은 결과 (2026-12-30, 모델 에셋 89742196461893):

- Blender 축 (x, y, z)가 Roblox 메시 축 (-x, z, y)로 들어온다. Blender에서 앞을 -Y로 만들면 Roblox에서 -Z가 앞이 된다. 그래서 탑 템플릿 25개는 전부 `MeshPart` 하나로 두었다 (모델로 감싸 방향을 고칠 필요가 없었다).
- 광장 템플릿 6개는 모델이고 기준점이 바닥 가운데다. `Fence`와 `Pedestal`의 파트 이름은 `Mesh`다.
- 37개 모두 `CollisionFidelity = Box`다. 가져온 `MeshPart`는 이 값을 써도 바뀌지 않으므로 `AssetService:CreateMeshPartAsync(Content.fromUri(MeshId), { CollisionFidelity = Box })`로 새로 만든다. 템플릿을 다시 넣을 때도 이렇게 한다.
- `Config.Lobby.Templates`의 가로등, 나무, 울타리, 풍선 크기는 실제 메시 크기로 고쳤다.

## 15. 로딩 화면과 넓은 광장 (2026-12-30)

2026-12-30에 만들다가 멈췄다. 15.2와 15.3은 게임에 들어 있다. 15.4는 계획이고 게임에는 없다 (만들던 코드는 `wip/plaza/`). 15.5는 코드가 들어 있고 꺼져 있다 (`Config.Lesson.Enabled`). 넓은 광장이 들어가기 전까지 광장의 자리와 크기는 13.1절이 맞다.

근거는 `TinTumult/AGENTS.md` 11절(사용자 지정)이다. 넓은 광장이 들어가면 13.1절의 자리와 크기는 이 절이 대신한다. 태그, 프롬프트, 템플릿 규칙은 13절 그대로다.

바꾸기 전에 잰 값 (걷는 속도 20): 스폰에서 탑 문 1.1초, 상점 1.0초, 진열 1.0초, 도장대 0.7초, 연습 코스 0.6초, 순위판 1.7초. 광장은 130 × 46스터드. 구역 표지는 없었다.

### 15.1 분담

| 파트 | 맡는 경로 | 하는 일 |
|---|---|---|
| M 로딩 화면 | `ReplicatedFirst.Loading`(폴더 전체), `Client.Controllers.Travel`, `tools/test_loading.luau` | 접속할 때의 화면, 팁, 광장과 탑을 오갈 때의 짧은 화면 |
| N 광장 | `Server.Lobby.*`, `Server.Services.Lobby`, `Client.Controllers.Plaza`, `Config`의 `Config.Lobby` 표만, `tools/test_lobby.luau`, Edit의 `Workspace.Lobby` | 넓은 광장, 구역 여섯, 표지, 조경, 움직이는 것 |
| 리드 | 나머지 전부. `Services.Round`, `Round.State`, `Services.Movement`, `Services.Tower`, `Controllers.Movement`, `Controllers.Arrival`, `Main` 둘, `Config`의 다른 표, 생성 도구로 만드는 메시, 문서, 플레이, 저장 | 속도, 입장과 퇴장 신호, 대표 구조물 |

M과 N은 하위 에이전트가 맡는다. 같은 폴더와 같은 Studio를 쓴다.

- 해도 되는 것: 맡은 경로의 스크립트와 파일 쓰기, Edit에서 `execute_luau`(문법 검사, 순수 모듈을 불러 숫자 검사). 스크립트는 Studio에 먼저 쓰고, `src/`로 받는 것은 리드가 한다. Lune 테스트 파일(`tools/`)만 로컬에 쓴다. 스크린샷은 N만 찍는다.
- 하지 않는 것: 셸 명령(Lune, node, git), 플레이 시작과 정지, 플레이스 저장, 생성 도구와 에셋 검색, 기기 시뮬레이터, 권한과 보안 설정, Open Cloud, Blender. 리드가 한다.
- `Config.luau`는 N이 `Config.Lobby` 표만, 리드가 나머지를 고친다. 통째로 덮어쓰지 말고 자기 줄만 바꾼다.

### 15.2 이동 신호와 붙잡기 (리드가 만든다, M이 쓴다)

- 입장: 판이 `Active`일 때 아직 안 들어간 플레이어가 1층 바닥판 가장자리에서 `Config.Tower.DoorMargin`(6스터드) 안에 오면 서버가 들어간 것으로 치고 그 사람 층의 출발 발판으로 옮긴다. 그 뒤 `Notice "Arrive", n`이 온다 (1층도 온다).
- 퇴장: 판이 끝나면 들어갔던 사람에게 `Notice "Depart"`가 먼저 오고 `Config.Round.Depart`(0.3초) 뒤에 광장으로 옮긴 다음 `Notice "Arrive", 0`이 온다.
- `Controllers.Movement.hold(on: boolean)`: 켜면 걷기 속도 0, 이동기 꺼짐. 끄면 서버가 정한 속도로 돌아간다. 부른 쪽이 반드시 끈다.
- 속도는 서버가 정한다: 플레이어 속성 `WT_Speed`. 광장 `Config.Lobby.Speed`(32), 연습 구역 안과 탑 안 `Config.Move.Speed`(20). 연습 구역은 `Config.Lobby.Practice.Zone = { MinX, MaxX, MinZ, MaxZ }`이다 (N이 정한다). 연습 코스의 거리는 속도 20으로 계산한 것이라 구역 안에서는 빨라지면 안 된다.
- `Net.round()`의 속성 `ThemeName`: 이번 탑의 테마 이름(한국어, 예: "장난감 상자"). 없을 수 있다.
- 플레이어 속성 `WT_ClientReady`: 클라이언트의 `Main`이 `init`을 다 돌리면 참이 된다.
- 플레이어 속성 `WT_Loaded`: 접속 화면이 걷히기 시작하면 M이 참으로 한다 (로컬).

### 15.3 로딩 화면 (M)

- `ReplicatedFirst.Loading`(Folder) 안에 LocalScript `Main`, ModuleScript `Cover`(화면), `Tips`(팁 표와 고르기, 순수 로직), `Look`(색, 글꼴, 시간. 순수 표). 이 폴더는 가장 먼저 오므로 `ReplicatedStorage`나 HUD의 모듈을 부르지 않는다. 색과 글꼴은 `HUD.Tokens`와 같은 값이어야 하고 테스트가 대조한다.
- `Cover`: `show({ label, place, line, instant? })`, `change({ label?, place?, line? })`, `hide()`, `visible(): boolean`, `shownFor(): number`. 여러 번 불러도 한 장만 뜬다. `ScreenGui.DisplayOrder`는 다른 모든 화면 위, `ResetOnSpawn = false`.
- 화면: 어두운 단색 바탕(`Ink`)에 느린 움직임 하나. 위쪽 가운데에 제목 "와르르 타워"(글자마다 층 색, 조금씩 비뚤게), 가운데 아래에 작은 글("이동 중"), 큰 장소 이름, 인사말 한 줄, 그 아래 "팁" 표지와 팁 한 줄, 오른쪽 아래 구석에 진행 표시(여덟 칸 작은 탑이 아래부터 차오르고 와르르 무너지기를 되풀이). 바탕은 화면 전체, 글은 `DeviceSafeInsets` 안. 다른 게임 화면의 문구와 모양을 옮기지 않는다.
- 팁 16개쯤 (최소 12개). 한 줄 한글 30자 안팎, 749×388 화면에서 한 줄. 4.5초마다 부드럽게 바뀌고 바로 앞의 것을 다시 고르지 않는다. 조작 팁은 지금 쓰는 입력(키보드·터치·패드)에 맞는 것만 고른다. 코드와 `Config`로 확인한 사실만 쓰고, 숫자는 테스트가 `Config`와 대조한다. 상점 이야기는 다섯 개에 하나 이하, 혜택을 알려 주는 말로만 쓴다.
- 접속: `RemoveDefaultLoadingScreen()` 뒤 화면을 띄우고, `game:IsLoaded()`, 내 캐릭터, `WT_ClientReady`, 광장(`Workspace.Lobby.Plaza`), 광장 모델의 속성 `Preload`(쉼표로 이은 자식 이름, N이 적는다)에 적힌 것의 `PreloadAsync`가 끝나면 닫는다. 최소 1.5초, 최대 10초. 걷는 시간 0.4초. 가짜로 기다리지 않는다. 떠 있는 동안 `Movement.hold`.
- 오갈 때 (`Travel`): 들어갈 때는 서버 판정보다 조금 먼저(가장자리에서 11스터드) 클라이언트가 스스로 띄운다. "Arrive"가 오면 붙잡고, 그 층의 출발 발판이 보이고 0.7초 이상 떴으면 걷는다. 1.5초를 넘기지 않는다. "Arrive"가 1.2초 안에 안 오면 그냥 걷고, 그 자리에서 벗어났다 다시 올 때까지 다시 띄우지 않는다. 나올 때는 "Depart"에 띄우고 "Arrive" 0 뒤에 같은 방식으로 걷는다. 위험물에 맞거나 떨어져서 같은 층으로 옮겨지는 "Arrive"에는 띄우지 않는다.
- 장소 이름과 인사말: 탑은 "탑 1층"과 "이번 탑: <테마 이름>", 유령은 "탑 n층"과 유령 안내, 광장은 "탑 앞 광장"과 짧은 말.
- 디버그: `ReplicatedFirst.Loading`의 숫자 속성 `DebugHold`(기본 0, Studio에서만 듣는다)만큼 화면을 더 붙잡는다. Studio에서는 `LocalPlayer.WT_CoverDebug`(BindableFunction): `show, hide, state, tip(n), next`.

### 15.4 광장 (N)

좌표는 월드 x, z. 탑은 원점(48×48), 스폰에서 탑은 +Z 쪽이다. 탑을 보고 설 때 오른쪽이 -X다. `Yaw` 0은 앞이 -Z.

| 구역 | 표지 (아이콘 이름) | 대표 구조물 템플릿 (가로×높이×깊이) | 자리와 방향 | 바닥 |
|---|---|---|---|---|
| 가운데 광장 | 없음 | `Fountain` 22×16×22, 가운데 (-18, -156) | 반지름 46 안팎, 스폰 (-18, -132)에서 탑을 본다 | 크림 |
| 탑 입구 | 탑 (`bell`) | `Gate`(있음) | (-18, -30.8) | 넓은 길, 폭 24 |
| 상점 | 상점 (`shop`) | `ShopHouse` 30×26×20 | (-66, -92), 스폰 쪽을 본다 | 민트 |
| 꾸미기 | 꾸미기 (`sparkle`) | `StyleMirror` 24×26×8 | (30, -92), 스폰 쪽을 본다 | 보라 |
| 순위 | 순위 (`title`) | `Trophy` 18×28×18 | (-150, -150), +X를 본다 | 금색 |
| 출석 | 출석 (`calendar`) | `StampCalendar` 24×26×8 | (104, -150), -X를 본다 | 하늘색 |
| 연습 | 연습 (`jump`) | `Sneaker` 26×20×12 | 뒤쪽 (-18, -225)부터, 코스는 z -262 안팎 | 연한 풀색 |

- 자리는 20스터드 안에서 옮겨도 된다. 지켜야 하는 것: 스폰에서 탑 문까지 5초 안, 가장 먼 구역까지 15초 안 (속도 32), 길 폭 16 이상, 스폰에서 카메라를 한 바퀴 돌리면 모든 표지가 다른 것에 가리지 않고 보인다, 표지 글자 높이는 스폰까지 거리의 0.055배 이상 (폰에서 15픽셀쯤), 표지는 앞뒤 양면.
- 리드가 생성 도구로 만든 메시를 `ServerStorage.Templates`에 표의 이름으로 넣는다. 기준점은 바닥 가운데, 앞은 -Z. 아직 없으면 지금처럼 파트로 대신 짓는다. 템플릿이 들어오면 Edit에서 다시 짓기만 하면 바뀌어야 한다.
- 꾸미기 구역에는 진열대 셋(`WT_Display`, 속성 `Slot` = `"trail"`, `"dash"`, `"land"`)을 두고 자기 자리의 것만 돌려 보여 준다. 상점 구역에는 기존 `Stall`을 누르는 자리로 쓴다. 출석 구역에는 `StampStand`, 순위 구역에는 순위판 둘과 시상대 셋.
- 빈 평지로 두지 않는다: 화단과 큰 나무, 가로등, 길가 소품, 낮은 언덕, 단 차이(경사 20도 이하, 폭 16 이상). `ServerStorage.Templates.Tower`의 소품(`Prop_Dice`, `Prop_Blocks`, `Prop_Rocket`, `Prop_Hourglass`, `Prop_Spring`, `Prop_Gear`, `Bell` 등)을 크게 키워 장난감 조형물로 다시 쓴다. 먼 배경(언덕, 큰 블록, 구름)을 둔다.
- 꾸미는 소품은 충돌을 끄거나 상자·원기둥 하나로 둔다. 속도 32로 달려도 걸리는 문턱이 없어야 한다 (한 번에 0.6스터드 넘는 단은 경사로).
- 움직이는 것은 클라이언트가 한다: 태그 `WT_Spin`(속성 `Speed` 도/초), `WT_Bob`(속성 `Height`, `Period`), 분수 물(ParticleEmitter), 깃발. 탑 안에 있을 때는 멈춘다. 매 프레임 테이블을 만들지 않는다.
- 예산: 인스턴스 1,500개, 광원 40개. 순수 배치 검사(`Lobby.Rules`, `tools/test_lobby.luau`)를 새 배치에 맞춰 고친다: 구역까지의 시간, 표지가 보이는지(스폰 카메라 높이에서 직선 검사), 길 폭과 빈 길, 겹침, 예산, 연습 코스.
- `Config.Lobby.Build`를 2로 올리고 Edit에서 `Workspace.Lobby.Plaza`를 다시 지어 놓는다. `SpawnLocation`도 새 자리로 옮긴다. `Baseplate`는 색만 바꾼다.

### 15.5 튜토리얼 (리드)

처음 온 사람만 접속하자마자 시작한다: 저장에 `taught`가 없고 `stats.rounds`가 0이고, `player.Presence`가 `Connected`이고, 아직 스폰에서 30스터드 안에 있을 때. 단계와 시간은 `Config.Lesson`, 판정은 서버가 한다.

| `WT_Lesson` (플레이어 속성) | 하는 일 | 다음으로 넘어가는 때 |
|---|---|---|
| 0 | 없음 | |
| 1 뛰어오르기, 2 이단 점프, 3 대시, 4 벽 차기 | `Config.Lobby.Practice.Start`에 세우고 화면 위에 누를 키와 한 줄. 다음 발판이 금빛으로 빛난다 (`Controllers.Guide`) | 코스의 발판 n+1에 선다 (두 번 잇달아 본다). 한 번에 더 가면 단계를 건너뛴다 |
| 5 끝 | "성공!" 알림 | 1.5초 |
| 6 문 | 이동 화면을 덮고 스폰으로 옮긴다. 화살표가 탑 문을 가리키고 광장 안내 한 줄이 다시 뜬다 | 탑에 들어가거나 40초 |

- 건너뛰기: 단계 1~4 내내 구석의 버튼 (키보드·패드는 왼쪽 아래, 터치는 왼쪽 위). 리모트 `Lesson`, 인자 없음. 끝낸 사람도 건너뛴 사람도 `taught`가 참이 되고 바로 6으로 간다. 보상이 없으므로 손해도 없다.
- 다시 보기: 연습 구역의 누름 자리 (태그 `WT_Lesson`).
- 1~5 동안 조작 카드, 광장 안내 한 줄, 아래쪽 메뉴를 숨긴다. 구매 이야기는 없다.
- 옮길 때 `Notice "Arrive", -1`(연습장) 또는 `0`(스폰)이 온다. 카메라는 `Controllers.Arrival`이 돌리고 화면은 `Controllers.Lesson`이 덮는다. 접속 화면이 아직 떠 있으면 글만 바꾼다.
- 코스는 다른 사람과 같이 쓴다. 플레이어끼리 부딪치지 않고, 판의 인원으로 세지 않으므로 서로 막지 않는다. 단계 중에 스스로 탑에 들어가면 거기서 끝난 것으로 친다.
- 기록: 온보딩 퍼널 1 `Player Joined`, 2 `Lesson Started`, 3 `Jumped Up`, 4 `Double Jumped`, 5 `Dashed`, 6 `Wall Kicked`, 7 `Entered Tower`. 건너뛰면 `LessonSkipped`(값은 단계 번호) 하나만 남기고 퍼널에는 더 적지 않는다. 퍼널은 뒤 단계를 적으면 앞 단계를 채워 버려서 건너뛴 사람이 해낸 사람으로 보이기 때문이다.
- 디버그: `WT_Debug:Invoke("lesson", userId, "start" | "skip" | "new" | "state")`. `new`는 첫 방문처럼 다시 시작한다.

## 9. 결정 기록

근거는 `docs/research/movement.md`와 `docs/research/server-authority.md`에 있다. 2026-12-29에 리드가 정했다.

| 결정 | 이유 |
|---|---|
| 이동기는 Humanoid 기반으로 직접 구현한다. Character Controller Library는 쓰지 않는다 | 맞춤 능력이 Studio 베타이고, 게시한 게임의 실제 서버에서는 신청해서 승인받은 게임만 쓸 수 있다. 켜려면 사용자가 Studio 설정 세 곳을 손으로 바꿔야 한다. 벽 센서가 없어 벽 차기는 어차피 직접 판정해야 한다. 움직이는 발판 지원도 확인되지 않았다 |
| Server Authority는 첫 버전에서 끈다 | 실려 가는 발판이 그 모드에서 되는지 공식 예제가 없다. 폰에서 비용이 크다. 플레이어끼리 부딪치지 않아 치트 피해가 순위와 보상에 한정된다. 서버 검사(5.5절)로 대신한다 |
| 나중에 켤 수 있게 짠다 | 입력은 Input Action System만 쓴다. 이동과 장애물 계산은 "시각을 받아 결과를 내는" 함수로 둔다 |
| 움직이는 장애물은 서버가 정의만 주고 클라이언트가 서버 시계로 계산한다 (M2) | 끊김이 없고 복제 비용이 정의 한 번이다. CFrame과 함께 `AssemblyLinearVelocity`, `AssemblyAngularVelocity`를 넣어 플레이어를 싣는다. 복제된 Anchored 파트에 넣은 속도가 안 먹으면 클라이언트가 발판을 직접 만든다. M2 첫 작업으로 시험한다 |
| 위험물은 클라이언트가 자기 캐릭터만 검사하고 바로 옮긴다 (M2) | 반응이 즉시라 폰에서 억울함이 적다. 무시하는 치트는 층당 최소 시간으로만 걸린다 |
| 층 통과는 서버가 위치를 보고 판정한다 | 클라이언트의 `Touched`와 신고를 믿지 않는다 |
| 플레이스의 스트리밍 설정은 기본값(켜짐)을 둔다 | 클라이언트 코드는 파트가 늦게 오거나 나갔다 들어오는 것을 전제로 짠다 (태그 신호로 등록하고 푼다) |
| 패드의 대시는 X 버튼 | 자체 `InputAction`이라 자유롭게 묶을 수 있다 |
