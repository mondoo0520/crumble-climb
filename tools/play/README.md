# 자동 등반 테스트

실제 캐릭터를 실제 물리로 움직여 탑을 오른다. 걷기(`Humanoid:Move`), 점프, 대시만 쓰고 자리나 속도를 직접 바꾸지 않는다.

- `climb_server.luau`: 서 있는 탑의 배치를 다시 뽑아 실제 파트와 대조하고, hop 목록을 `ReplicatedStorage.WT_ClimbPlan`에 둔다.
- `climb_client.luau`: 그 목록대로 오른다. 결과는 `LocalPlayer.WT_ClimbLog`에 계속 갱신한다.

둘 다 파일 내용을 통째로 `execute_luau`에 넣는다. 만든 값은 플레이를 멈추면 사라진다.

## 구간 계획

난이도는 층이 정한다 (1~3층 1, 4~6층 2, 7~8층 3). 1층에는 움직이는 구간을 놓지 않는다.

| 층 | 난이도 | 계획 A | 계획 B |
|---|---|---|---|
| 1 | 1 | SteppingStones | LongGap |
| 2 | 1 | HighSteps | MovingPads |
| 3 | 1 | SpinBars | ClosingDoors |
| 4 | 2 | DashGaps | SweepBridge |
| 5 | 2 | VanishPads | ZigzagWalls |
| 6 | 2 | BounceChain | Medley |
| 7 | 3 | Chimney | MovingPads (되풀이) |
| 8 | 3 | LaserLane | SpinBars (되풀이) |

A와 B를 합치면 14종이 다 나온다. B의 7~8층은 1종씩 난이도 3으로 한 번 더 본다.

## 돌리는 순서

플레이를 시작한 뒤 차례대로 한다. 1~4는 Server, 5~6은 Client 데이터모델이다.

**1. 붕괴를 끄고 계획을 넣는다.** `plan`은 다음에 짓는 탑부터 먹는다. 시작할 때 이미 지은 탑은 무작위라서 한 판을 넘겨야 한다. 붕괴를 끄면 한 판은 10분까지다.

```lua
local hook = game.ServerStorage.WT_Debug
hook:Invoke("collapseOn", false)
hook:Invoke("plan", { "SteppingStones", "HighSteps", "SpinBars", "DashGaps", "VanishPads", "BounceChain", "Chimney", "LaserLane" })
return hook:Invoke("phase", "Active")
```

계획 B는 이 줄로 바꾼다.

```lua
hook:Invoke("plan", { "LongGap", "MovingPads", "ClosingDoors", "SweepBridge", "ZigzagWalls", "Medley", "MovingPads", "SpinBars" })
```

**2. 새 탑을 짓게 한다.** `Intermission`일 때는 부르면 `ok = false`가 나온다. 먼저 `state`의 `phase`가 `Active`인지 본다.

```lua
return game.ServerStorage.WT_Debug:Invoke("phase", "Intermission")
```

**3. 탑이 바뀌었는지 보고 시작한다.** `towerReady`가 true이고 층의 구간이 계획과 같아야 한다. 대기 시간(20초)이 지나면 판이 저절로 시작하므로 `phase`가 이미 `Active`여도 된다.

```lua
local hook = game.ServerStorage.WT_Debug
local state = hook:Invoke("state")
local ids = {}
for n = 1, 8 do
	local floor = workspace.Tower:FindFirstChild("Floor" .. n)
	ids[n] = floor and floor:GetAttribute("SectionId") or "?"
end
if state.phase == "Intermission" and state.towerReady then
	hook:Invoke("phase", "Active")
end
return state.phase .. " " .. tostring(state.towerReady) .. " " .. table.concat(ids, ",")
```

구간이 계획과 다르고 `SteppingStones`면 그 층은 배치를 못 뽑아 대체 구간이 들어간 것이다.

**4. 1층으로 보내고 `climb_server.luau`를 돌린다.** `phase`가 `Active`가 된 뒤에 한다.

```lua
return game.ServerStorage.WT_Debug:Invoke("tp", game.Players:GetPlayers()[1].UserId, 1)
```

`climb_server.luau`의 반환값에서 모든 층이 `same = true`여야 한다. false인 층에서는 클라이언트 스크립트가 오류로 멈춘다.

**5. `climb_client.luau`를 돌린다.** 바로 돌아온다. 상수는 파일 맨 위에 있다 (시작 층, 끝 층, 층마다 시도 횟수, 층마다 시간 제한).

**6. 결과를 읽는다.** 도는 중에도 읽을 수 있다. 멈추려면 `WT_ClimbLog`를 지운다.

```lua
return game.Players.LocalPlayer.WT_ClimbLog.Value
```

둘째 계획은 같은 플레이에서 1부터 다시 하면 된다. 정상까지 갔으면 판이 저절로 끝나므로, 판 끝 화면이 지난 뒤에 한다. 두 계획을 이어 돌리는 데 약 7분 걸렸다.

`climb_client.luau`는 이번 판의 목록이 생길 때까지 60초를 기다린다. 길어서 보내는 데 시간이 걸리니 1과 동시에 넣어도 된다.

## 못 오른 층 넘기기

`state`가 `failed`면 `stoppedAt` 층에서 멈춘 것이다. 결과를 먼저 옮겨 적는다 (다시 돌리면 지워진다). 그다음 Server에서 그 층을 통과 처리하고 다음 층으로 보낸다. `tp`만 부르면 게임이 아는 층은 그대로라서 `clear`가 먼저다.

```lua
local hook, id, k = game.ServerStorage.WT_Debug, game.Players:GetPlayers()[1].UserId, 5 -- k: 멈춘 층
if not hook:Invoke("clear", id, k).ok then
	return "아직 안 됨"
end
return hook:Invoke("tp", id, k + 1)
```

`climb_client.luau`의 `START_FLOOR`를 `k + 1`로 바꿔 다시 돌린다. 같은 판이면 `climb_server.luau`는 다시 안 돌려도 된다. 8층에서 멈췄으면 거기서 끝이다.

## 결과 읽는 법

- `state`: `running`, `done`, `failed`(어느 층을 못 오름), `error`(스크립트나 준비가 잘못됨, `error`에 이유)
- `floors[]`: `id` 구간, `tier` 난이도, `seconds` 걸린 시간, `waited` 그중 때를 기다린 시간, `tries` 시작 발판에서 출발한 횟수
- `frameMs`, `slowFrames`: 평균 프레임 시간(17 안팎이 정상)과 50ms를 넘긴 프레임 수. 느리면 결과를 믿지 않는다.
- `probes`: ZigzagWalls와 Chimney에서만. 벽 옆 점프 꼭대기에서 일부러 점프를 눌러 본 결과(`did`가 `wall`이면 벽 차기, `double`이면 이단 점프). `wall`은 몇째 벽인지, `feet`와 `wallTop`은 그때 발과 벽 윗면의 높이(층 기준)다. 벽 차기가 나가면 그대로 이어서 오른다. `afterLate`가 true면 바로 앞 벽도 꼭대기에서 찬 것이다. `PROBE`를 false로 하면 안 한다. `rayOverWallTop`이 양수면 몸 중심에서 나가는 광선이 벽 위로 지나간다 (발 높이 광선은 따로다).
- `climbs`, `laps`: 벽 구간을 오르기 시작한 횟수와 끝까지 오른 횟수. `LAPS`를 3으로 하면 층마다 세 번 오르며 연달아 꼭대기에서 차기, 다른 순서로 차기, 정해진 높이에서 차기를 한 번씩 한다.
- `kicks`, `flatKicks`: 벽 차기 횟수와, 그중 0.25초 안에 5도 못 오른 것. `rows`는 찬 직후 10프레임의 발 높이, 수직 속도, 수평 속도, Humanoid 상태, MoveDrive 켜짐이다. `touch`는 찰 때, `touchLater`는 속도를 잃은 때 몸 둘레에 있던 파트 이름이고 `*`는 부딪히지 않는 파트다.
- `saves`: 남은 이단 점프로 겨우 살린 hop과 그때 발판에서 벗어난 거리(`off`). 정해진 동작만으로는 모자랐다는 뜻이라 통과했어도 본다. `RESCUE`를 false로 하면 안 쓴다.
- `notes`: 점프나 대시가 예상과 다른 동작으로 나간 기록
- `fails[]`: `hop` 번호, `kind`, `at` 그때 발의 자리(층 기준), `miss` 목표와의 차이, `reason`

`miss.along`은 진행 방향 차이(음수면 모자람, 양수면 넘침), `side`는 옆 차이, `up`은 가장 높이 오른 발과 목표 높이의 차이다.

| `reason` | 뜻 |
|---|---|
| `short` | 목표에 안 닿고 다른 데 내림 |
| `head` | 올라가다 머리를 부딪히고 안 닿음 |
| `wall` | 벽을 못 차고 떨어짐 |
| `hazard` | 위험물에 닿아 돌아감 |
| `fell` | 탑 밖으로 떨어져 돌아감 |
| `wait` | 지나갈 때가 두 주기 안에 안 옴 |
| `stuck`, `slipped` | 걷다가 막힘, 발판에서 미끄러짐 |
| `not counted` | 도착했는데 층 통과가 안 됨 |
| `time` | 층 시간 제한을 넘김 |

실패했다고 바로 게임 문제는 아니다. 같은 hop에서 되풀이되는지, `miss`가 늘 같은 쪽인지 보고, 사람이 그 자리를 한 번 해 본 뒤에 정한다.

# 두 명 테스트

클라이언트 둘을 진짜로 띄워 서로 보이는지, 한 명이 유령일 때 다른 한 명이 완등하는지, 결과 표, 나가기와 늦게 들어오기를 본다. 사람 손은 필요 없다. 약 2분 걸린다. 창이 셋 더 뜨고 메모리를 5GB쯤 쓴다.

- `two_server.luau`: 순서대로 진행하고 결과를 JSON으로 돌려준다. 테스트 인자가 `"wt-two"`일 때만 돈다.
- `two_client.luau`: 그 클라이언트의 화면에 보이는 것을 서버에 답한다.

순서:

1. 플레이스를 저장한다. 창이 여럿 뜨는 동안 Studio가 죽은 적이 있다.
2. `RobloxGames/MULTICLIENT-IN-USE.txt`가 없는지 보고, 게임 이름과 시각을 적어 만든다. 있으면 다른 게임이 하는 중이니 기다린다.
3. Edit에서 `two_server.luau`를 ServerScriptService의 Script로, `two_client.luau`를 StarterPlayerScripts의 LocalScript로 잠깐 넣는다.
4. Edit의 `execute_luau`에서 `game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "wt-two")`를 부른다. 끝날 때까지 기다렸다가 결과를 돌려주니 `timeout`을 400쯤으로 준다.
5. 넣은 스크립트 둘을 지우고 `MULTICLIENT-IN-USE.txt`를 지운다.

새로 뜬 창이 "The version of Roblox Studio is out of date"에서 멈추면 Studio가 도는 동안 새 버전이 깔린 것이다. 테스트가 띄운 그 창만 끄고, 저장한 뒤 플레이스를 닫고, `Roblox/Versions`의 새 버전 폴더에 있는 `RobloxStudioBeta.exe`로 다시 연다.

클라이언트는 한 번에 둘을 넘기지 않는다. 늦게 들어오는 사람은 한 명이 나간 뒤에 부른다.
