# 와르르 타워 (Crumble Climb) 프로젝트 사실

이 게임만의 사실을 적는다. 공통 규칙은 `AGENTS.md` 1부, 설계는 `PLAN.md`, 파트 사이 약속은 `docs/CONTRACT.md`가 기준이다.

## 어디에 무엇이 있나

| 무엇 | 위치 |
|---|---|
| 플레이스 | placeId `78807227010026`, universeId `10796790213`. Studio의 `studio_id`는 바뀔 수 있으니 매번 `list_roblox_studios`에서 placeId로 고른다. 2026-12-29에 빈 Baseplate(스크립트 0개, 스트리밍 켜짐)임을 확인하고 쓰기 시작했다 |
| 계획서 | `PLAN.md` |
| 설계 계약서 | `docs/CONTRACT.md` |
| 조사 메모 | `research.md`(시장), `docs/research/movement.md`, `docs/research/server-authority.md` |
| 스크립트 사본 | `src/` (인스턴스 경로대로) |
| 로컬 테스트 | `tools/` (Lune으로 순수 로직을 돌린다) |
| 테스트 계획 | `docs/TESTPLAN.md` (개발 중에 미룬 확인. 계획한 마일스톤을 다 만든 뒤 한 번에 한다. 개발 중에는 문법 검사와 스크린샷만 한다) |
| GitHub 저장소 | `mondoo0520/crumble-climb` (공개) |
| 수치 | `ReplicatedStorage.Shared.Config` |
| 테스트 훅 | `ServerStorage.WT_Debug:Invoke(op, a, b)` (플레이 중 서버에서). op 목록은 계약서 7절 |

## 도구

- Lune 0.11.2 (독립 Luau 실행기, winget `Lune.Lune`): `%LOCALAPPDATA%\Microsoft\WinGet\Packages\Lune.Lune_Microsoft.Winget.Source_8wekyb3d8bbwe\lune.exe`. 새 셸에서는 `lune`으로도 된다. 실행: `lune run tools/test_tower.luau`.
- 순수 로직(도달 범위, 검증기, 구간 배치, 보상 계산)은 로컬에서 먼저 쓰고 Lune 테스트를 통과시킨 뒤 Studio에 넣는다.
- Studio → `src/` 내보내기: `tools/studio_export.luau`를 `execute_luau`(Edit)로 돌리고 `node tools/pull.js <runId>`를 돌린다. 스크립트 내용이 Studio 로그 파일을 거쳐 오므로 손으로 다시 쓰지 않는다. 방법은 계약서 1절.

## 사용자가 정한 것

1. 게임을 한 번에 2~3개씩만 만든다. 이 게임은 2026-12-29에 개발 차례를 받았다.
2. 하위 에이전트는 Opus 5.6으로 돌린다. 한 번에 3개까지.
3. 파트를 만들기 전에 그 파트와 관련 있는 선행 게임 2~3개의 홍보 영상이나 플레이 영상을 본다. 본 영상과 얻은 것은 아래 "본 영상"에 적는다. 수준과 접근만 참고하고 모양이나 고유 명칭은 가져오지 않는다.
4. 파트마다 수익화 연결(상점 위치, 재화 흐름, 상품을 붙일 자리)을 먼저 정하고 만든다. 실제 Robux 상품은 사용자가 승인한 뒤에만 만든다.
5. 검증을 마친 묶음마다 공개 저장소에 커밋하고 푸시한다. 계정 경로, 이메일, 키, Roblox 계정 이름은 올리지 않는다.

## 리드가 정한 것 (이유는 계약서 9절)

1. 이동기는 Humanoid 기반으로 직접 구현한다. Character Controller Library는 쓰지 않는다.
2. Server Authority는 첫 버전에서 끈다.
3. 움직이는 장애물은 클라이언트가 서버 시계로 계산한다.
4. 층 통과는 서버가 위치를 보고 판정한다.

## 본 영상

파트를 만들기 전에 본 선행 게임 영상과 얻은 것. 자세한 메모는 `docs/research/videos.md`.

| 날짜 | 파트 | 영상 | 얻은 것 |
|---|---|---|---|
| 2026-12-29 | HUD, 탑 구간, 라운드 | https://www.youtube.com/watch?v=lDZt9dJQljU | Tower of Hell: 시계는 위 가운데, 오른쪽 위는 플레이어 목록 자리. 구간마다 색을 바꿔 올라온 높이가 읽힌다 |
| 2026-12-29 | 이동기, 첫 1분, 상점 | https://www.youtube.com/watch?v=bM6sO35Za60 | Nullscape: 대시 충전 표시가 안 보여 처음 하는 사람이 오래 헷갈린다. 메뉴를 거쳐 첫 판까지 약 85초 |
| 2026-12-29 | 무너짐, HUD, 광장, 완등 연출 | https://www.youtube.com/watch?v=OhhtlLLvArU | Lava Rising Difficulty Chart Tower: 라운드 중에는 메뉴 버튼을 숨긴다. 위층이 어두워 발판이 안 읽히는 점은 피한다 |
| 2026-12-29 | 상점, 설정 | https://www.youtube.com/watch?v=rCtTEWakvd0 | Tower of Hell 새 메뉴: 3열 카드, 낀 것은 체크, 가진 것은 글자와 흐림, Robux 코인 묶음은 맨 아래. 설정은 같은 창의 탭 |
| 2026-12-29 | 결과 창, 수익화 지점 | https://www.youtube.com/watch?v=Ns9-ZZVZjEw | Keyboard Dumpling Tower: 완등 보상은 가운데 카드 한 장과 버튼 하나. 오르는 중 가격 버튼이 늘 떠 있는 점은 피한다 |
| 2026-12-29 | HUD 버튼 | https://www.youtube.com/watch?v=HkvjUvlKub4 | Obby but you shrink: 왼쪽 2x2 아이콘 버튼. 글자가 없어 뜻을 알기 어렵다. 창은 열리지 않았다 |
| 2026-12-29 | 광장, 순위판 | https://flood-escape-2.fandom.com/wiki/Leaderboard (글, 영상 아님) | Flood Escape 2: 이름·XP·순위 20줄 판과 상위권 단상이 있었고 판은 나중에 없앴다. 검색 요약으로만 확인 |
| 2026-12-29 | 광장, 소리 | https://devforum.roblox.com (오비 피드백 글 검색 요약, 영상 아님) | 광장에 순위판·상점이 먼저 보이면 헷갈린다, 판 중 음악이 크다, 구매 팝업은 띄우지 말라는 의견 |
| 2026-12-30 | 외형 (M5) | https://bloxodes.com/wiki/tower-of-hell/sections , https://tower-of-hell.fandom.com/wiki/Twister (검색 요약, 영상 아님) | Tower of Hell: 구간마다 이름·색·정체가 따로 있고, 큰 회전 구조물 하나가 그 구간의 얼굴이 된다. 우리도 구간마다 큰 대표 소품 하나와 발판 껍데기 하나를 준다 |
| 2026-12-30 | 외형 (M5) | https://devforum.roblox.com/t/i-wonder-how-to-make-a-high-quality-themed-obby/812049 , https://www.creation.dev/blog/roblox-obby-design-guide (검색 요약, 영상 아님) | 허공의 민짜 발판 대신 주제에 맞는 물건(연필, 책)으로 발판을 만든다, 체크포인트는 눈에 띄게 다르게 한다는 조언. 발판을 과자·블록·쿠션 같은 장난감 모양으로, 시작·도착 발판은 따로 모양을 줬다 |
| 2026-12-30 | 넓은 광장 | https://www.youtube.com/watch?v=yyu93FD1Apo | Anime Vanguards 로비: 구역마다 큰 네온 표지와 전용 입구, 자기 조명 색. 가운데에 화단과 큰 나무, 누르는 자리 바닥에 빛나는 원과 이름표, 경사로로 단 차이 |
| 2026-12-30 | 넓은 광장 | https://www.youtube.com/watch?v=3V96AoUjS2Q | Rivals 로비(성탄 업데이트 영상): 게임 시작으로 가는 넓은 가운데 길 양쪽에 진열을 늘어놓고, 벽 순위판을 가운데 가까이에 둔다. 표지는 길 끝에서도 읽힌다 |
| 2026-12-30 | 로딩 화면, 첫 화면 | https://www.youtube.com/watch?v=SQ5VAUr4zU0 | Flood Escape 2 첫 접속: 시작 전에 어두운 화면과 안내 창이 여러 장 겹쳐 뜬다. 이 점은 피한다. 로딩 화면 배치는 사용자가 준 참고 그림을 따랐다 |
| 2026-12-29 | 라운드, 소리 | https://www.roblox.com/games/1962086868/Tower-of-Hell (검색 요약, 영상 아님) | Tower of Hell: 누가 완등하면 남은 시간이 빨리 흐른다. 광장 배치와 소리 설명은 찾지 못했다 |

## 에셋

만든 것과 가져다 쓰는 것의 ID. 바꾸면 여기도 고친다.

### Studio 생성 도구로 만든 메시 (2026-12-30, 사용자 계정에 에셋으로 남는다)

`ServerStorage.Templates`에 모델로 들어 있다. 모델의 기준점은 바닥 가운데, 앞은 -Z다. 광장 짓는 코드가 복제해 쓴다.

| 이름 | 크기 (스터드) | 에셋 ID | 메시 ID | 비고 |
|---|---|---|---|---|
| `Stall` 상점 가판대 | 7.8 × 13 × 5.2 | 93230320644935 | 71516286710243 | 안 보이는 `Prompt` 파트에 누름 표시가 붙는다 |
| `Gate` 탑 입구 문 | 27 × 26 × 5.4, 통로 폭 15.8 | 86446324697838 | 119893691661531 | 기둥에만 충돌 상자 |
| `BoardFrame` 순위판 틀 | 16 × 17.2 × 3.6 | 121548394680592 | 117284458393532 | `Face` 파트(13.4 × 10)가 순위판 면 |
| `StampStand` 도장대 | 8 × 8 × 7.2 | 78193243894641 | 129077038164504 | 두 번째로 뽑은 것 |
| `ShopHouse` 상점 (선물 상자 지붕) | 27.1 × 32 × 19.1 | 97639005631562 | 113002566606658 | 아래 여섯은 2026-12-30에 넓은 광장의 대표 구조물로 뽑았다. 한 번에 하나씩, 다시 뽑은 것은 없다 |
| `StyleMirror` 꾸미기 거울 | 19.7 × 27 × 12.8 | 99571499247459 | 139588581917165 | |
| `Trophy` 순위 트로피 | 24.7 × 28 × 19.2 | 85003992646142 | 86860689276332 | 금색을 부탁했는데 살구색에 가깝게 나왔다 |
| `StampCalendar` 출석 달력 | 24.3 × 24 × 15.9 | 86872727745847 | 73568621259360 | |
| `Sneaker` 날개 운동화 (연습) | 22.3 × 21 × 19.5 | 77032617648115 | 75821171712009 | |
| `Fountain` 종 분수 | 18.3 × 21 × 18.4 | 127249131169883 | 134837021916018 | |
| (안 씀) 도장대 첫 시도 | - | 84490816841074 | - | 옆으로 누운 모양이라 버렸다. 계정에는 남아 있다 |

### Blender로 만든 모델 (2026-12-30, M5)

리드가 Blender로 직접 만들었다. 작업 파일은 `art/blender/crumble_props.blend`, 내보낸 파일은 `art/blender/export/crumble_props_v1.glb` (둘 다 저장소에 올리지 않는다). 메시 37개, 삼각형 합 11,972개, 가장 큰 것이 1,524개 (한도 20,000). 재질과 텍스처는 없고 색은 게임이 테마 색으로 칠한다.

업로드 (2026-12-30): Open Cloud로 `crumble_props_v1.glb`를 모델 에셋 **89742196461893** (이름 "CrumbleClimb props v1", 심사 통과)로 올렸다. 모델 에셋 1개와 그 안의 메시 37개가 사용자 계정에 남는다 (지우는 것은 Creator Dashboard에서만 된다). 첫 요청은 Roblox 쪽 처리에서 "Unknown Error"로 끝나 에셋 ID가 나오지 않았고, 같은 파일을 한 번 더 보내서 됐다. 실패한 요청이 계정에 무엇을 남겼는지는 확인하지 못했다. 이 파일은 다시 올리지 않는다.

Studio에 넣은 결과: 메시 37개가 만든 크기 그대로(1미터 = 1스터드) 들어왔다. 축은 Blender (x, y, z)가 Roblox 메시 축 (-x, z, y)로 온다: Blender의 앞(-Y)이 Roblox의 -Z, 위(Z)가 Y다. 가져온 파트는 충돌 방식에 값을 써도 바뀌지 않아서 `AssetService:CreateMeshPartAsync`로 상자 충돌(`Box`)인 파트를 새로 만들어 바꿔 넣었다 (37개 전부). 템플릿은 `ServerStorage.Templates.Tower`의 메시 파트 25개와 `ServerStorage.Templates`의 모델 6개(`Lamp`, `Tree`, `Tree2`, `Fence`, `Pedestal`, `Balloons`, 메시 파트 12개)다. Workspace에 넣었던 원본 모델은 지웠다.

`art/blender/export/crumble_props_v2.glb`는 UV를 넣어 다시 내보낸 파일이고 쓰지 않았다 (올리지 않았다). 작업 파일 `.blend`는 이 상태로 저장돼 있다.

크기는 가로×높이×깊이(스터드), 괄호 안은 삼각형 수.

| 묶음 | 개수 | 이름과 크기 |
|---|---|---|
| 발판 껍데기 (복제해 발판 크기로 늘인다) | 8 | `Skin_Brick` 8×1.5×8 (188), `Skin_Cake` 8×1.5×8 (296), `Skin_Cloud` 8×1.5×8 (492), `Skin_Cookie` 8×1.5×8 (380), `Skin_Cushion` 8×1.5×8 (236), `Skin_Drum` 8×1.5×8 (292), `Skin_Plank` 8×1.5×8 (176), `Skin_Stone` 8×1.5×8 (44) |
| 고정 발판·위험물 껍데기, 기둥 | 5 | `Hazard_Spikes` 4×4×4 (188), `Pad_Goal` 12×1×12 (380), `Pad_Start` 10×0.4×10 (76), `Pad_Step` 4×5×4 (232), `Post` 2×10×2 (232) |
| 정상과 골 | 3 | `Belfry` 22.5×21.75×5.2 (564), `Bell` 7×8.3×7 (584), `GoalFlag` 2.923×8.44×0.68 (172) |
| 구간 대표 소품 | 9 | `Prop_Blocks` 3.6×6.72×2.3 (204), `Prop_Bricks` 3.9×7.11×4 (792), `Prop_Dice` 5.45×6.469×4.56 (1524), `Prop_Door` 5.3×7.7×2.661 (452), `Prop_Emitter` 3.851×7.254×4.287 (252), `Prop_Gear` 6.1×7.332×1.6 (352), `Prop_Hourglass` 3.9×7×4 (268), `Prop_Rocket` 4.97×7.7×4.304 (194), `Prop_Spring` 4.095×6.8×4.2 (564) |
| 광장 소품 | 12 | `Balloons_Balloon1` 2.5×3.25×2.5 (178), `Balloons_Balloon2` 2.6×3.37×2.6 (178), `Balloons_Balloon3` 2.4×3.13×2.4 (178), `Balloons_Strings` 3.213×6.844×1.4 (64), `Fence` 8×4.5×1.36 (174), `Lamp_Bulb` 2×1.9×2 (168), `Lamp_Post` 3.031×9.6×3.5 (392), `Pedestal` 4.2×3×4.2 (284), `Tree2_Crown` 6.848×7.95×7.2 (102), `Tree2_Trunk` 2.6×2.6×2.6 (56), `Tree_Crown` 7.6×6.6×7 (1008), `Tree_Trunk` 3×4.2×3 (56) |

이름과 쓰임의 약속은 `docs/CONTRACT.md` 14절. 구간마다 어떤 껍데기와 소품을 쓰는지는 `Server.Tower.Looks`에 있다.

### 소리 (Creator Store 무료 오디오)

표는 `Shared.Defs.Sounds`에 있다. 전부 라이선스 라이브러리 계정(ProSoundEffects, DistrokidOfficial, APMOfficial) 것만 골랐다. 이름과 설명만 보고 고른 것이라 사용자가 들어 보고 바꿔야 한다. 못 구한 것: 피격 소리(`hit`, 비어 있음), 거위 소리(금관 효과음으로 대신).

음량 (2026-12-30): 에셋마다 녹음 크기가 달라서 파형 최고값에 `volume`을 곱한 계산값으로 다시 잡았다. 작게 녹음된 `double_jump`(2.5), `warn`(2), `collapse`(2), `speedup`(1.5), `bell_door_bell`(3)은 1을 넘기고 음악 두 곡은 0.2와 0.15로 낮췄다. 귀로 맞춘 값이 아니다.

## Studio를 열면 보이는 것

- 광장은 플레이스에 놓여 있어서 Edit에서도 보인다 (`Workspace.Lobby.Plaza`, 2026-12-30부터). 실행 중에는 이것을 그대로 쓰고 다시 짓지 않는다. 광장의 계획(`Server.Lobby.Layout`, `Pieces`, 템플릿)을 바꾸면 `Config.Lobby.Build` 번호를 올리고 Edit에서 광장을 다시 지어 저장한다. 번호가 다르면 게임이 시작할 때 경고를 내고 스스로 다시 짓는다.
- 탑은 판마다 새로 생기므로 **플레이를 눌러야 보인다**. Edit에서는 탑 자리가 비어 있다.
- 바닥판과 출발 발판의 색도 Edit에 칠해 두었다 (전에는 실행 중에만 칠했다).

## 배운 것

- 벽 차기는 몸 중심과 발 두 높이에서 벽을 찾는다 (`Movement.findWall`). 중심만 보면 점프 꼭대기에서 짧은 벽을 넘겨 이단 점프가 나간다. 아바타 체형에 따라 루트가 발 위 1.7~3.2로 달라서 작은 체형으로만 시험하면 안 보인다.
- 결과 행의 `floor`는 층 번호가 아니라 통과한 층의 개수다. 유령은 무너진 층을 건너뛴다.
- `screen_capture`는 `AlwaysOnTop` BillboardGui(ProximityPrompt 기본 안내 포함)를 찍지 않는다. 안내가 뜨는지는 `ProximityPromptService.PromptShown`으로 본다.
- 카메라 방향은 `Camera.CFrame`에 한 번 쓰면 기본 카메라 스크립트가 이어받는다 (`Controllers/Arrival`). 흔들림은 `Humanoid.CameraOffset`으로만 준다. 회전을 건드리면 그 방향이 남는다.
- 구간을 바꾸면 `tools/play/`의 자동 등반으로 실제로 오를 수 있는지 본다 (한 판 1분 반~3분). 사람 기준 난이도는 이것으로 알 수 없다.
- 위험물에 맞으면 클라이언트가 스스로 층 출발 발판으로 간다 (`Obstacles`의 `sendBack`). 그래서 서버의 위치 검사는 출발 발판에 내려앉는 이동을 세지 않는다.
- 훅 `clear`는 `fast`를 켠 뒤에 부른다. 층 최소 시간이 5~7초라 그냥 부르면 거절된다.
- `generate_mesh`는 부탁한 크기를 지키지 않고, 부를 때마다 계정에 에셋을 하나 올린다. 뽑은 뒤 Edit에서 크기를 맞춘다.
- 플레이 화면과 훅 결과에는 Roblox 계정 이름이 나온다. 스크린샷은 `art/`(저장소 제외)에만 둔다.

- `execute_luau`에서 `HttpService`로 로컬 서버를 부를 수 없다. 이 체험의 에이전트 권한에서 네트워크가 꺼져 있고 HTTP 허용 목록이 비어 있다 (`get_permissions`). 켜려면 사용자가 Studio 설정을 바꿔야 해서 쓰지 않는다. `get_permissions`의 응답은 아주 길다. 꼭 필요할 때만 부른다.
- `print`한 내용은 Studio 로그 파일(`%LOCALAPPDATA%\Roblox\logs\*_Studio_*_last.log`)에 `[FLog::CreatorOutput]` 줄로 바로 찍힌다. 한 줄이 1,000자쯤에서 잘린다. 내보내기 도구가 이 길을 쓴다.
- 층 높이 40, 바닥판 두께 2면 바닥판 밑면이 38이라, 구멍 밑이 아닌 곳에서는 발이 33보다 높이 올라갈 수 없다 (키 5). 도착 발판을 34에서 30으로 내리고 오름 기둥을 뒀다.
- Studio 베타 기능은 게시 서버에서 안 돌 수 있다. Character Controller Library의 맞춤 능력은 베타 동안 승인받은 게임만 게시 서버에서 쓸 수 있다 (2026-12-29 기준).
- Humanoid 입력(`Humanoid.Jump = true`, `Humanoid:Move`)은 `PreSimulation`이나 `PostSimulation`에서 쓰면 무시된다. `RenderStepped`나 `PreAnimation`에서 써야 먹는다. `Humanoid:ChangeState(Jumping)`과 속도 쓰기는 언제든 먹는다 (2026-12-29 플레이 실측. 걷기 0 대 11.6스터드, 점프 0 대 7.31).
- 이 Studio 판의 플레이에서는 `PlayerScripts`에 `PlayerModule`이 없다 (`RbxCharacterSounds`와 우리 폴더뿐). `PlayerModule:GetControls()`로 기본 조작을 끄는 코드는 못 쓴다. `WaitForChild("PlayerModule")`은 끝없이 기다린다.
- 이동기 실측 (2026-12-29, 평지, 괄호는 계산값): 걷기 20.03 (20), 점프 높이 7.31 (7.2)·거리 11.0 (10.8), 이단 점프 높이 13.2 (13.2)·거리 17.75 (17.7), 바닥 대시 18.0 (18), 공중 대시 18.3 (18)·낙하 0.04 (0), 점프+대시 29.3 (28.8), 벽 차기 상승 6.89 (7)·거리 11.98 (12). `Config.Move`는 고치지 않았다.
- 탑 한 채는 파트 약 185개 (층당 최대 25), Edit에서 조립 0.12초. 예산 1,600의 12%다.
- `execute_luau`(Server)에서 `require(Services.Tower)`를 하면 게임이 쓰는 것과 **다른 모듈 사본**이 온다. 상태가 없어서 `floorAt`이 0을 준다. 플레이 중 상태는 `WT_Debug` 훅이나 속성으로 본다. 좌표 계산처럼 상태가 없는 함수만 직접 부른다.
- Edit에서는 `RunService:IsServer()`가 false라 `Net.get`이 끝없이 기다린다. 서비스 모듈을 Edit에서 통째로 돌리지 않는다.
- 임시 HUD를 화면 폭의 25%, 높이의 6%로 묶었더니 788×663에서 글자가 9~22px로 나왔다. 42%, 9%로 풀었다. 세 칸짜리 띠는 폭 40% 안팎이 필요하다.
- 구간 14종으로 지은 탑 한 채는 파트 195~231개다 (가장 무거운 층은 `LaserLane` 난이도 3으로 42개). Edit에서 조립 0.14~0.34초.
- Edit에서 `require`는 고치기 전 모듈을 캐시한다. 고친 뒤에는 `loadstring(Source)`로 새로 읽어 확인한다 (`setfenv`로 `script`와 `require`를 바꿔 준다).
- 움직이는 발판: 고정 파트의 CFrame과 속도를 같이 쓰면 캐릭터가 실려 간다. 플레이 실측으로 8초에 발판 7.84, 캐릭터 7.91, 어긋남 최대 0.15. 회전 원판은 반 바퀴에 0.5 밀린다.
- 튕김 발판은 높이 20 설정에 실측 19.85. 사라지는 발판은 켜짐 1.2초, 꺼짐 0.8초가 서버 시계 계산과 어긋남 0.
- `SteppingStones`의 발판은 반반으로 상자 또는 원기둥이다. 원판이 보인다고 `SpinBars`가 아니다.
- 하위 에이전트가 권한 요청 창에서 멈추면 사용자만 풀 수 있다. M2의 효과·테마 파트가 그렇게 섰고, 리드가 멈춘 뒤 남은 일(`Themes`를 Studio에 넣기)을 직접 했다.
- 하위 에이전트는 셸 명령을 돌리지 않는다 (M3부터). 셸 권한 창에서 두 번 섰기 때문이다. 에이전트는 파일과 Studio 편집만 하고, 테스트 실행과 내보내기는 리드가 한다. M3의 상점 파트는 이렇게 바꿔 다시 띄웠다.
- 한글은 고른 글꼴과 상관없이 엔진의 대체 글꼴로 나온다 (기본 글꼴 8종에서 한글 폭이 같았다). 글꼴 선택은 숫자와 영문에만 보인다.
- `UserGameSettings.MouseDeltaSensitivity`는 마우스에만 걸린다. 터치와 패드의 카메라 감도는 여기서 못 바꾼다.
- 플레이 테스트에서 탑 입구로 옮긴 직후의 `"clear"`는 실패할 수 있다 (입장 판정이 다음 검사 때 난다). 결과의 `ok`를 보고 한 번 더 부른다.
- Studio에서 API 접근이 꺼져 있으면 저장은 메모리로 돈다 (`WT_DataMode = "memory"`). 접속 0.2초 안에 프로필이 준비된다.
- 화면 방향은 `StarterGui.ScreenOrientation = LandscapeSensor`로 고정했다 (M3). HUD를 가로 화면에만 맞췄기 때문이다.
- 기기 시뮬레이터(`StudioDeviceSimulatorService`)는 플레이 전에 기기를 고르고, 플레이 중에는 Client에서 바꾼다. 이 Studio 창에서는 `iphone_14`의 뷰포트가 749×388로 나온다. 끝나고 `StopSimulationAsync()`로 되돌려도 시뮬레이터 툴바는 열린 채 남는다 (사용자만 닫을 수 있다).
- 훅으로 판을 `Active`로 바꾼 직후에는 입장이 몇 초 동안 인정되지 않는다. `"clear"`는 `ok`가 나올 때까지 0.5초 간격으로 다시 부른다.
- 1080p에서 전역 배율은 1.90이다. 설계 32px인 상단 띠가 60px이 돼서 띠에만 줄이는 배율을 따로 걸었다 (48px).
- 게임패스 구매 직후의 소유는 `PromptGamePassPurchaseFinished` 신호를 믿는다. 패스를 만들기 전에 다시 확인하는 단계를 넣을지 정한다.

## 진행

| 마일스톤 | 상태 | 저장 버전 | 보고 |
|---|---|---|---|
| M1 핵심 루프 | 리드 확인 끝. 사용자 플레이 판단 대기 | 12 (2026-12-29) | `docs/reports/M1.md` |
| M2 구간·장애물·효과·테마 | 리드 확인 끝. 사용자 플레이 판단 대기 | 17 (2026-12-29) | `docs/reports/M2.md` |
| M3 성장·저장·UI | 리드 확인 끝. 실제 저장은 사용자가 API 접근을 켠 뒤 확인 | 26 (2026-12-29) | `docs/reports/M3.md` |
| M4 광장·순위·소리·마감 | 리드 확인 끝. 소리는 사용자가 들어 봐야 한다 | 35 (2026-12-30) | `docs/reports/M4.md` |
| M5 외형 (윤곽 다양화) | 만들었다. 코드와 템플릿 37개가 들어갔다. 6.4절 목록 중 안 한 것은 보고에 있다 | 41 (2026-12-30) | `docs/reports/M5.md` |
| 테스트 단계 (M5까지 만든 뒤) | 리드가 한 번 돌렸다: Lune 묶음 10개, Edit 비교, 플레이 2번, 테마 스크린샷. 고친 것 2건. 사람이 볼 것과 사용자 손이 필요한 것은 `docs/TESTPLAN.md` 5, 6절에 남아 있다 | 43 (2026-12-30) | `docs/reports/TEST.md` |
| 광장을 Edit에 놓기 | 사용자가 Studio를 열었을 때 빈 화면이라고 해서 광장을 플레이스에 놓았다. 플레이를 한 번 켜서 다시 짓지 않고 시작하는 것을 봤다 | 44 (2026-12-30) | `docs/reports/TEST.md` 5절 |
| 하위 에이전트 플레이와 수정 | 3바퀴 돌렸다 (플레이 5번). 구간 14종을 실제 물리로 올랐고 두 판 완등했다. 고친 것 3건: 창을 가리던 플레이어 목록, 유령 결과 문구, 꼭대기에서 안 나가던 벽 차기. 남은 것은 보고에 있다 | 48 (2026-12-30) | `docs/reports/PLAY.md` |
| 게임을 모르는 에이전트의 첫 플레이와 수정 | 첫 플레이와 사용자 확인 항목 다섯 개를 시켰다. 고친 것: 도착 카메라, 무너짐 떨림과 함께 떨어지기, 유령 빛, 정상 7초와 종, 광장 안내, 참가 20코인, 밤 밝기, 상점 말, 결과 창. 새 에이전트로 한 번 다시 봤다. 남은 것은 보고에 있다 | 50 (2026-12-30) | `docs/reports/FIRST-PLAY.md` |
| 첫 플레이에서 남은 것 넷과 폰 화면 | 다음 발판을 금색으로 표시, 카메라를 가리는 도장대·가판대·종 기둥 흐리게, 혼자일 때 결과 창을 내 기록으로 채움, 입어 보기를 느리고 잘 보이게, 폰에서 상점과 겹치던 카드와 대시 버튼 숨김 | 52 (2026-12-30) | `docs/reports/FIRST-PLAY.md` 7절 |
| 하위 에이전트 플레이 두 번(PC, 폰)과 두 명 테스트 | 고친 것 12건: 시작 카메라, 다음 발판 화살표, 몸을 가리는 발판, 금색 진하게, 광장의 무너짐 경고, "유령" 글자, 착지 효과, 노치 있는 폰의 화살표 자리, 폰 상점의 목록 표시, 카드 말, 결과 화면 글자 둘. 클라이언트 둘로 한 테스트 두 번에서 오류 없음 | 57 (2026-12-30) | `docs/reports/FIRST-PLAY.md` 8절 |
| M6 로딩 화면, 넓은 광장, 튜토리얼 | 멈췄다. 로딩 화면과 광장 속도 32는 들어 있다. 넓은 광장은 없고, 튜토리얼은 꺼 두었다 | 64 (2026-12-30) | 아래 "멈춘 곳" |

## 멈춘 곳 (2026-12-30)

사용자가 원반 결투에 집중하기로 해서 M6을 만드는 중에 멈췄다. 저장된 버전 64는 열리고, 플레이를 한 번 켜서 탑에 들어가는 것까지 봤다.

들어 있는 것

- 로딩 화면 (`ReplicatedFirst.Loading`, `Client.Controllers.Travel`): 접속할 때와 광장에서 탑을 오갈 때. 팁 27개.
- 광장 걷는 속도 32, 탑 안 20. 1층 바닥판에서 6스터드 안에 오면 들어간 것으로 친다.
- 튜토리얼 코드 (`Services.Lesson`, `Round.LessonSteps`, `Controllers.Lesson`, `HUD.Lesson`). `Config.Lesson.Enabled = false`라 안 뜬다. 두기로 한 근거는 `PLAN.md` 5.4절.
- 광장 대표 구조물 메시 여섯 개 (`ServerStorage.Templates`). 아직 놓은 곳은 없다.

넓은 광장을 이어서 하는 방법

- 만들던 코드는 `wip/plaza/`에 있다: `ConfigLobby`(`Config.Lobby` 표), `Layout`, `Pieces`, `Rules`, `Signs`. 끝까지 만든 것이 아니고 돌려 본 적도 없다. 게임에는 전의 광장 코드가 그대로 들어 있다.
- 손대지 않은 것: `Lobby.Builder`, `Services.Lobby`, `Controllers.Plaza`, `tools/test_lobby.luau`. 새 배치에 맞춰 고쳐야 한다. 계획은 `docs/CONTRACT.md` 15.4절.
- 코드가 다 되면 다섯 파일을 Studio에 넣고, Edit에서 광장을 다시 짓고(`Build` 2), `SpawnLocation`을 옮기고, `Controllers.SeeThrough`의 `PLAZA`에 새 구조물 이름을 더한다.
- 광장 모델에 속성 `Preload`(쉼표로 이은 자식 이름)를 적어야 접속 화면이 그것까지 기다린다.

튜토리얼을 켜기 전에 할 것

- 연습 코스의 발판 다섯 개에 속성 `Step` 1~5, 다시 보기 누름 자리에 태그 `WT_Lesson`. 지금 광장에는 둘 다 없다.
- `Config.Lesson.Enabled`를 `true`로 바꾸고 끝까지, 건너뛰기, 리셋, 다시 접속, 화면 크기 셋을 본다.

못 본 테스트 (`docs/TESTPLAN.md` M6 절에서 결과 칸이 빈 것)

- 로딩 화면을 폰, 태블릿, 1080p에서 보기. 팁이 바뀌는 것, 10초 시간 제한, 판이 끝나 광장으로 돌아올 때, 문 앞에서 돌아서거나 리셋했을 때 화면이 걷히는지.
- 스폰에서 구역까지 달린 시간, 표지가 폰에서 읽히는지 (넓은 광장이 있어야 한다).
- 상점, 출석, 순위판, 연습 코스가 속도 32에서도 전처럼 되는지.
- 게임을 모르는 에이전트의 첫 플레이 (총괄 세션이 띄운다).

사용자 손이 필요한 것

- 게시, Robux 상품과 배지 만들기, Studio의 API 접근 켜기(실제 저장 확인), 콘텐츠 등급 설문, 소리 들어 보기. 자세한 것은 `docs/TESTPLAN.md` 5, 6절.
