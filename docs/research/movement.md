# 이동 시스템 엔진 조사 (2026-12-29)

문서만 읽고 쓴 메모다. Studio에서 돌려 본 것은 없다. **추론**은 문서 사실에서 끌어낸 것, **미확인**은 문서에서 못 찾은 것이다. 라이브러리는 CCL로 줄여 쓴다.
출처: [I] [CCL 개요](https://create.roblox.com/docs/characters/character-controller-library) · [C] [맞춤 능력](https://create.roblox.com/docs/characters/character-controller-library/custom-abilities) · [Q] [빠른 시작](https://create.roblox.com/docs/characters/character-controller-library/quick-start) · [S] [액션 슬롯 표](https://github.com/Roblox/creator-docs/blob/main/content/en-us/includes/action-slots.md) · [A] [IAS](https://create.roblox.com/docs/input/input-action-system) · [SA] [Server Authority](https://create.roblox.com/docs/projects/server-authority) · [H] [High-Fidelity Motion 공지](https://devforum.roblox.com/t/studio-beta-high-fidelity-motion-leveling-up-roblox-character-movement/5023799) · [BP] Studio `get_best_practices` (2026-12-15판) · [SK] Studio 스킬 `rbx-server-authority`, `rbx-input-action-system`

## 1. 켜는 방법
- 플레이스를 저장한다. File > Beta Features에서 "AvatarAbilities Character Controller Library"를 켜고 Studio를 다시 연다. Avatar Settings > Movement > Motion System에서 **Classic Movement**를 고른다 [C][H][BP].
- High-Fidelity는 고르지 않는다. 오르기·수영과 사용자 애니메이션을 지원하지 않고, 기본과 다른 속도에서는 동작이 어색할 수 있다 [H].
- `Workspace.PlayerScriptsUseInputActionSystem = Enabled`가 CCL 기능 전체의 조건이다 [H]. 스크립트로 못 쓰는 속성이라 [Workspace](https://create.roblox.com/docs/reference/engine/classes/Workspace) 손으로 켠다. 60FPS를 넘는 기기에서 느려지는 문제 때문에 `UseFixedSimulation`도 켜라고 한다 [H].
- 패키지 설치 안내는 없고 `require("@rbx/AvatarAbilities")`로 쓴다 [C]. `StarterPlayer.LuaCharacterController`에 `LuaCharacterController` 값이 있지만 [StarterPlayer](https://create.roblox.com/docs/reference/engine/classes/StarterPlayer), 위 설정 창과 같은 스위치인지는 미확인.
- Humanoid의 상태 기계와 이동을 `ControllerManager` 기반 능력으로 대체한다 [I][BP]. 호환 층이 일부 Humanoid 속성 변경을 능력 속성으로 복사한다. 양방향은 아니다 [Q].
- R15 전용인지, R6도 되는지는 미확인. R15로 고정하고 시험한다.

## 2. 능력 정의와 컨텍스트
- 필드 [I]: `Name`, `Labels`, `TimedLabels{OnStart, OnStop, Consumes}`, `StartsWhen`, `RunsWhile`, `Blocks`, `Stops`, `Suspends`, `ExclusiveGroup{Name, Priority}`, `Input`, `Configuration`, `State`, `TrackUIState`.
- `Input` 필드 [I]: `InputName`, `Mode`(Press/Hold/Toggle), `Repeats`, `OutlivesInputWhile`, `ActionSlot`, `CustomIcon`, `CustomIconActive`, `CustomIconInvalid`, `TrackValidity`.
- 콜백 [I]: `OnSetup`, `OnStart(m, a, hadLabel)`, `OnUpdate(m, a)`(**활성인 동안 매 프레임**), `OnStop`(강제 중단 포함), `OnTeardown`, `GetUIStateOverride(m, a, uiState)`. 양보(yield) 금지, `Destroy` 등 일부 작업 금지. 속성 쓰기와 물리 조작은 된다.
- `ManagerContext` [I]: `AbilityOwner`(캐릭터), `AbilityManager`(능력 추가·제거·조회, 예제에 `HasLabel`), `BodyParts`, `ControllerManager`(nil일 수 있음), `RootCFrame`, `RootLookVector`, `RootUpVectorY`, `TaskSynchronize()`. 문서가 "포함한다"고만 적어 전부가 아닐 수 있다.
- `AbilityContext` [I]: `Configuration`(읽기 전용), `State`(복제되고 롤백됨), `Local`(복제·롤백 안 됨). 다른 필드를 직접 쓰면 오류.
- 내장 능력 [Q]: Climbing, Crouching, Dead, FallingDown, Freefall, GettingUp, Jumping, NoLocomotion, Running, Sitting, Slipping, Sprinting, Swimming, Turning. 물건 잡기·들기·던지기 계열도 있다 [C] (정확한 이름은 미확인).
- 속도 20: `ControllerManager.BaseMoveSpeed = 20`이 지상과 공중에 함께 걸린다. `Running.SpeedMultiplier`는 지상에만 걸린다 [Q]. **`BaseMoveSpeed`를 권장** (추론: 구간 도달 거리 계산이 단순하다). 라이브러리가 이 값을 다시 덮는지는 시험한다.
- 점프 7.2: `Jumping.JumpHeight` 속성. `StarterPlayer.CharacterJumpHeight`에서 초기값을 받는다 [Q].
- 능력 목록은 `ReplicatedStorage.AbilityManagerCharacterConfig` 모듈로 정한다. `Presets.Abilities.HumanoidParity`가 웅크리기·질주·잡기 계열을 뺀 목록이다 [C]. **이것을 권장**: 2~6번 슬롯이 빈다 (추론).

## 3. 센서
- 전체 목록 [I]: `Ground`, `IsMoving`, `MoveInput`(벡터), `Ceiling`, `Climb`, `Water`, `WaterSurface`, `Sit`, `Tipped`, `Tool`, `LookDirectionInput`, `RotateToLookDirectionInput`.
- **벽 센서는 없다.** 맞춤 센서를 등록하는 방법도 문서에 없다(미확인). `Climb`은 오를 수 있는 면용이라 벽 대용이 아니다.
- 공중은 `Not(Sensor.Ground)` (문서 Glide 예제). 낙하는 내장 `Freefall` 능력이 있고 조건에서 능력을 이름으로 참조할 수 있다 [I]. 점프 상승 중에도 Freefall이 활성인지는 미확인.
- 벽 판정은 콜백에서 `workspace:Raycast`로 한다. 시뮬레이션 안에서 쓸 수 있는 함수다 [WorldRoot](https://create.roblox.com/docs/reference/engine/classes/WorldRoot). 결과를 라벨로 직접 올리는 API는 문서에 없어 `StartsWhen`에는 못 쓴다. 그래서 점프 입력으로 시작한 뒤 `OnStart`에서 가른다.

## 4. 이동기 세 개
| 이동기 | 판단 | 근거 |
|---|---|---|
| 대시 | 가능 (추론) | 문서 예제에 공중 허용과 1회 제한 라벨만 더한다 |
| 이단 점프 | 가능 (추론) | 라벨만으로 표현된다. 점프 입력을 내장 Jumping과 같이 쓰는 부분은 미확인 |
| 벽 차기 | 일부 가능 | 선언식으로는 안 되고 레이캐스트가 필요하다. "같은 벽"은 라벨로 못 나타내서 속성으로 기억한다 |

- 속도 계산 (중력 196.2, `v = sqrt(2gh)`): 높이 6은 48.5, 높이 7은 52.4, 대시는 18 / 0.2 = 90.
- 벽 차기 "수평 12"는 기준이 모호하다. 찬 높이로 돌아올 때까지 12면 22.5, 최고점까지 12면 45다. 스케치는 22.5로 했다. **계약서에서 기준을 정해야 한다.**
- 문서 예제의 충격량(80)은 한 번 밀고 끝이라 거리가 마찰과 공중 제어에 좌우된다. 18스터드를 맞추려면 `OnUpdate`에서 속도를 유지하고 `OnStop`에서 줄인다 (추론).
- 대기 1.5초를 대시 시작부터 재려면 `OnStart`에, 끝부터 재려면 `OnStop`에 라벨을 둔다. 스케치는 시작 기준이다.

공통 머리말: `local AA = require("@rbx/AvatarAbilities")`, `local R, S = AA.Rule, AA.Identifiers.Sensor`. 아래는 전부 **미검증**이다.
```lua
-- UNVERIFIED: Dash
local Dash = { Name = "Dash", Labels = { "Dashing" }, State = { Dir = Vector3.zero }, TrackUIState = true,
	StartsWhen = R.All(R.Not("DashCooldown"), R.Not("AirDashUsed")), RunsWhile = "DashWindow",
	Input = { InputName = "Dash", Mode = "Press", ActionSlot = 2, TrackValidity = true },
	TimedLabels = { OnStart = { DashWindow = 0.2, DashCooldown = 1.5 } } }
function Dash.OnStart(m, a)
	local move = m.ControllerManager and m.ControllerManager.MovingDirection or Vector3.zero
	local flat = (if move.Magnitude > 0.1 then move else m.RootLookVector) * Vector3.new(1, 0, 1)
	a.State.Dir = if flat.Magnitude > 0.01 then flat.Unit else Vector3.zAxis
end
function Dash.OnUpdate(m, a)
	m.AbilityOwner.PrimaryPart.AssemblyLinearVelocity = a.State.Dir * 90 -- no fall while dashing
end
function Dash.OnStop(m, a)
	m.AbilityOwner.PrimaryPart.AssemblyLinearVelocity = a.State.Dir * 20 -- back to run speed
end
-- Latch: an air dash stays spent until landing
local AirDashLatch = { Name = "AirDashLatch", Labels = { "AirDashUsed" },
	StartsWhen = R.All("Dashing", R.Not(S.Ground)), RunsWhile = R.Not(S.Ground) }
```
```lua
-- UNVERIFIED: double jump with labels only (use alone, not together with AirJump below)
local DoubleJump = { Name = "DoubleJump", Labels = { "DoubleJumping" },
	StartsWhen = R.All(R.Not(S.Ground), R.Not("DoubleJumpUsed")), RunsWhile = "DoubleJumpWindow",
	Input = { InputName = "DoubleJump", Mode = "Press", ActionSlot = 1 },
	TimedLabels = { OnStart = { DoubleJumpWindow = 0.1 } } }
function DoubleJump.OnStart(m)
	local root = m.AbilityOwner.PrimaryPart
	local v = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(v.X, 48.5, v.Z)
end
local DoubleJumpLatch = { Name = "DoubleJumpLatch", Labels = { "DoubleJumpUsed" },
	StartsWhen = R.All("DoubleJumping", R.Not(S.Ground)), RunsWhile = R.Not(S.Ground) }
```
```lua
-- UNVERIFIED: wall kick + double jump in one ability, so one press never fires both
local AirJump = { Name = "AirJump", RunsWhile = "AirJumpWindow", StartsWhen = R.Not(S.Ground),
	Input = { InputName = "AirJump", Mode = "Press", ActionSlot = 1 },
	TimedLabels = { OnStart = { AirJumpWindow = 0.1 } } }
local function findWall(m)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { m.AbilityOwner } -- default filter type is Exclude
	for i = 0, 7 do
		local dir = CFrame.Angles(0, i * math.pi / 4, 0).LookVector
		local hit = workspace:Raycast(m.RootCFrame.Position, dir * 2.2, params)
		local id = hit and hit.Instance:GetAttribute("WallId") -- set by the tower assembler
		if id and math.abs(hit.Normal.Y) < 0.2 then return hit, id end
	end
	return nil, nil
end
function AirJump.OnStart(m)
	local root = m.AbilityOwner.PrimaryPart
	local v, hit, id = root.AssemblyLinearVelocity, findWall(m)
	if hit and id ~= root:GetAttribute("LastWallId") then
		root:SetAttribute("LastWallId", id)
		root.AssemblyLinearVelocity = hit.Normal * Vector3.new(22.5, 0, 22.5) + Vector3.yAxis * 52.4
	elseif not root:GetAttribute("AirJumpUsed") then
		root:SetAttribute("AirJumpUsed", true)
		root.AssemblyLinearVelocity = Vector3.new(v.X, 48.5, v.Z)
	end
end
-- Runs while airborne; landing recharges both moves
local Airborne = { Name = "Airborne", StartsWhen = R.Not(S.Ground), RunsWhile = R.Not(S.Ground) }
function Airborne.OnStop(m)
	m.AbilityOwner.PrimaryPart:SetAttribute("AirJumpUsed", false)
	m.AbilityOwner.PrimaryPart:SetAttribute("LastWallId", 0)
end
```
- 실제로 쓸 조합은 `Dash + AirDashLatch + AirJump + Airborne`이다. 탑 조립기가 찰 수 있는 벽 파트에 숫자 `WallId`(1부터)를 단다. 한 벽이 여러 파트면 같은 번호를 준다. 다른 플레이어의 몸을 벽으로 치는 문제도 같이 막힌다.
- 찬 직후 벽 쪽으로 입력하고 있으면 `AirController`가 다시 끌어당긴다 [AirController](https://create.roblox.com/docs/reference/engine/classes/AirController). 모자라면 0.1~0.2초 동안 `OnUpdate`로 수평 속도를 유지한다 (추론).

## 5. 입력
- `InputName`은 키가 아니라 논리 이름이다. CCL이 그 이름으로 입력 센서를 만들어 `StartsWhen`에 항상 더한다. 실제 키는 `ActionSlot`이 가리키는 `InputAction`과 `InputBinding`에서 온다 [I]. 직접 만든 `InputAction`을 `InputName`에 잇는 방법은 미확인.
- `ActionSlot`은 1~11번이고 0은 빈 슬롯 자동 배정이다. 터치에서는 1~7이 화면 버튼, 8~11이 넘침 메뉴다. 키를 바꾸는 기능은 "앞으로" 나온다고 적혀 있다 [S].
- 관련 슬롯 [S]: 1 = Space / A / 점프, 2 = 왼쪽 Shift / **L1**, 4 = **E** / X. **Shift와 X를 함께 가진 슬롯은 없다.** 기본값으로 2번(Shift + L1)을 쓰고 `PLAN.md`의 패드 X를 L1로 바꾸기를 권한다. 2번 `InputAction`에 `ButtonX` 바인딩을 더하는 방법은 문서에 없고 4번과 겹칠 수 있다.
- 두 능력이 슬롯 1을 같이 써도 되는지, 지상 점프를 시작한 누름이 공중 능력까지 이어지는지는 미확인.
- 터치 버튼: 슬롯 버튼이 자동으로 나오고 아이콘 세 종을 바꿀 수 있다 [I]. 크기와 위치를 바꾸는 방법은 미확인. 자체 버튼은 IAS로 가능하다: 44px 이상 `GuiButton`을 만들고 별도 `InputBinding`의 `UIButton`에 연결한다. 한 바인딩에 `KeyCode`가 있으면 `UIButton`은 무시된다 [A][BP]. 그 바인딩을 CCL 슬롯에 붙이고 기본 버튼을 숨기는 방법은 미확인이라 9번에서 시험한다.

## 6. 클라이언트에서 관찰하기
- `TrackUIState = true`면 정수 속성 `UIState`가 나온다: 0 숨김, 1 사용 불가, 2 준비, 3 사용 중. `AA.waitForAbility(character, "Dash", 10)` 뒤에 `AA.getAbilitySyncedStateForCharacter(character, "Dash")`로 받아 `GetAttributeChangedSignal("UIState")`를 듣는다 [I].
- 3이 되면 시작, 3에서 벗어나면 종료로 본다. 대기 중 상태는 `GetUIStateOverride`에서 `HasLabel("DashCooldown")`을 보고 임의의 정수(예: 4)를 돌려주면 된다 [I].
- 남은 시간을 주는 API는 문서에 없다. HUD는 시작 시각부터 1.5초를 직접 센다 (추론). 시작·종료 시그널, 라벨 복제 방식, 다른 플레이어의 `UIState`가 보이는지는 미확인.
- `AirJump`는 허탕일 때도 활성이 된다. 효과는 `UIState`가 아니라 `AirJumpUsed`와 `LastWallId`가 바뀔 때 낸다. 소리와 파티클은 콜백 밖 LocalScript에서 재생한다 [I][SK].

## 7. Server Authority와 이동기
- 등록은 서버에서 하고, 콜백은 **클라이언트 예측과 서버 판정 양쪽**에서 돈다 [I][C]. 문서는 `AuthorityMode`별로 나눠 설명하지 않는다. 끈 상태(`Automatic`)에서 어느 쪽이 도는지는 미확인이다. High-Fidelity 공지는 두 모드를 다 지원한다고 한다 [H].
- 켰을 때 지킬 것 [I][SK]: 상태는 `abilityCtx.State`나 캐릭터 루트의 속성에 둔다. Luau 변수와 `Local`은 롤백되지 않는다. 시간은 `time()`, 시드 없는 난수 금지, 콜백에서 소리 재생과 리모트 호출 금지(효과는 속성 변화를 보고 밖에서 그린다). Player에 단 속성은 예측되지 않으니 쓰지 않는다.
- 쓰는 물리 API(`ApplyImpulse`, `AssemblyLinearVelocity`, `Raycast`, `ControllerManager` 속성)는 모두 시뮬레이션 안에서 허용된다 [BasePart](https://create.roblox.com/docs/reference/engine/classes/BasePart) [ControllerManager](https://create.roblox.com/docs/reference/engine/classes/ControllerManager).
- 앵커된 움직이는 발판과 벽은 자동으로 예측되지 않는다 [SK]. 움직이는 벽을 차면 클라이언트와 서버의 레이캐스트 결과가 갈릴 수 있다 (추론).

## 8. 제한과 대안
- CCL과 맞춤 능력은 Studio 베타다 [C][BP]. **게시한 게임의 실제 서버에서 맞춤 능력이 도는지는 미확인이고 가장 큰 위험이다.**
- 베타 공지의 문제 [H]: 고프레임에서 느려짐(`UseFixedSimulation`으로 해결), Team Test 불안정(High-Fidelity 기준). CCL 자체의 버그 목록은 찾지 못했다.
- Humanoid 대안 개요 (추론. [BP]는 새 게임에 CCL을 권하므로 차선책이다):
  1. Avatar Settings를 Legacy Humanoid로 두고 `WalkSpeed = 20`, `JumpHeight = 7.2`로 한다.
  2. 입력은 IAS의 `DashAction`을 만들고 키마다 바인딩을 둔다. 이 경로면 Shift, 패드 X, 자체 터치 버튼을 다 자유롭게 묶는다. 점프는 내장 `JumpAction`을 읽는다 [SK].
  3. Server Authority를 켜면 공유 모듈을 `RunService:BindToSimulation()`에 묶고, 눌림은 지난 스텝의 `GetState()`와 비교해 잡는다. 대기와 충전은 루트 속성에 둔다 [SK].
  4. 끄면 같은 모듈을 로컬 캐릭터에만 돌리고 서버가 위치와 층 순서를 검사한다. 공중 판정은 `FloorMaterial == Air`, 벽 판정과 속도 설정은 4번 스케치와 같다.
- 참고 구현: Roblox의 [Platformer 템플릿](https://create.roblox.com/docs/resources/templates)에 이단 점프와 대시가 들어 있다. CCL로 만든 것인지는 미확인.

## 9. 리드가 먼저 시험할 것
1. **게시 서버**: 베타를 켜고 문서의 Dash만 넣어 비공개로 게시한 뒤 Roblox 앱으로 접속한다. 대시가 나가면 통과. 안 되면 바로 8번 대안으로 간다.
2. **점프 입력 공유**: 슬롯 1에 `AirJump`를 붙인다. 한 번 누르면 지상 점프만, 공중에서 다시 누르면 한 번만 더 뛰고, 길게 눌러도 이단 점프가 나가지 않으면 통과. 30회 반복한다.
3. **대시 거리와 제한**: 지상과 공중에서 10회씩 잰다. 18 ± 1스터드, 공중 두 번째 대시는 착지 전까지 안 나가고, 시작 1.5초 뒤 다시 나가면 통과.
4. **벽 차기**: `WallId`가 다른 벽 두 개 사이에서 번갈아 차지고, 같은 벽은 착지 전까지 안 차지며, 벽 쪽으로 입력한 채로도 목표 거리의 ±10% 안이면 통과. Server Authority를 켠 상태와 끈 상태에서 각각 한다.
5. **슬롯과 터치**: 실행 중 2번 슬롯의 `InputAction`을 찾아 `ButtonX`와 자체 버튼(`UIButton`) 바인딩을 더한다. 둘 다 대시가 나가고 기본 버튼을 숨길 수 있으면 통과. 안 되면 패드는 L1, 터치는 기본 버튼에 아이콘만 바꾼다.
