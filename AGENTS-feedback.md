# AGENTS.md에 반영해 달라는 것

오비·플랫포머 세션이 조사 단계에서 겪은 일이다. 1부는 직접 고치지 않고 여기에 적는다.

## 1. 10절: 조사 단계에서는 `get_best_practices`를 부를 수 없다 (2026-12-29)

- 무슨 일: 계획서 목차 7번은 "쓸 엔진 기능(`get_best_practices` 기준)"인데, 같은 절이 확인 전에는 Studio를 건드리지 말라고 한다. `get_best_practices`는 `studio_id`가 있어야 불리는 Studio 도구라서 조사 단계에서는 쓸 수 없었다. Creator Hub 문서(Context7 `/roblox/creator-docs`)로 대신 확인했다.
- 고칠 문장 (10절 목차 7번): "기술 계획: 쓸 엔진 기능(조사 단계에서는 Creator Hub 문서나 Context7 `/roblox/creator-docs`로 확인하고, 개발 첫 작업에서 `get_best_practices`로 다시 확인한다), 스크립트 구조, 저장, 에셋을 구하는 방법(2절 순서), 기기 대응"

## 2. 10절: 숫자를 싸게 모으는 방법을 적어 두면 좋다 (2026-12-29)

- 무슨 일: 통계 사이트를 게임마다 열지 않고 Roblox 공개 API를 내장 브라우저에서 불렀더니 게임 20여 개의 출시일, 방문 수, 동접, 서버 인원, 게임패스 가격을 호출 몇 번에 얻었다. 로그인이 필요 없었다.
- 더할 문장 (10절 조사 항목 끝): "여러 게임의 숫자는 Roblox 공개 API로 한 번에 받는다: 게임 정보 `games.roblox.com/v1/games?universeIds=<id,...>`, 게임패스 `apis.roblox.com/game-passes/v1/universes/<id>/game-passes?passView=Full&pageSize=100`, 이름으로 찾기 `apis.roblox.com/search-api/omni-search?searchQuery=<검색어>&sessionId=<아무 값>&pageType=all`. 장르별 실시간 상위 목록은 `rolearn.dev/genres/<장르>`에 있고 주소의 숫자가 universeId다. 일회성 상품 가격은 이 방법으로 안 나온다."

## 4. 7절: 권장 기능이 베타면 게시 서버에서 도는지부터 본다 (2026-12-29)

- 무슨 일: `get_best_practices`가 새 게임의 이동에 Character Controller Library를 권해서 계획서에 넣었다. 개발 조사에서 맞춤 능력이 Studio 베타이고, 게시한 게임의 실제 서버에서는 신청해서 승인받은 게임만 쓸 수 있다는 것을 알았다 (https://devforum.roblox.com/t/4863739/61). 켜려면 사용자가 Studio 설정 세 곳을 손으로 바꿔야 했다. Humanoid 기반 구현으로 바꿨다.
- 더할 문장 (7절 "옛 방식 대신 지금 권장되는 것을 쓴다" 항목 끝): "권장 기능이 베타이거나 신청제면 게시한 게임의 실제 서버에서 도는지와 사용자가 손으로 켜야 하는 설정이 있는지를 먼저 확인한다. 확인이 안 되면 안정된 방식으로 만들고, 나중에 옮길 수 있게 그 부분을 한 모듈에 모은다."

## 5. 3절: 순수 로직은 Lune으로 로컬에서 돌릴 수 있다 (2026-12-29)

- 무슨 일: Studio가 아직 안 열려 있어서 기다리는 동안 `winget install Lune.Lune`으로 독립 Luau 실행기를 깔았다. 계산, 표, 검증기 같은 순수 로직을 Studio 없이 테스트할 수 있다. Studio를 왕복하는 것보다 싸고, `src/` 사본이 저절로 생긴다.
- 더할 문장 (3절 표의 2단계 설명): "Roblox API를 안 쓰는 순수 로직은 Lune(`winget install Lune.Lune`)으로 로컬에서 먼저 돌려도 된다. `Vector3`는 `@lune/roblox`에서 받는다."

## 6. 사용자에게 먼저 묻는 항목을 새 규칙에 맞춘다 (2026-12-29)

- 무슨 일: 사용자가 이 세션에서 직접 "앞으로 로블록스 관련 명령은 허락받지말고 알아서 해라 이것좀 규칙에 추가해줘"라고 했다. 전역 `CLAUDE.md`의 "로블록스 작업" 절에 한 줄을 더했고 `claude-config`에 올렸다 (커밋 `9f51309`). `AGENTS.md`는 고치지 않았다.
- 고칠 문장 (사용자에게 먼저 묻는 항목이 적힌 곳): "Studio MCP 호출, 스크립트 쓰기와 고치기, 플레이 테스트 시작과 정지, 플레이스 저장, 도구 설치, 이미 있는 저장소에 올리기는 묻지 않고 한다. 먼저 묻는 것은 게임 게시, Robux 상품과 배지 만들기, 보안 설정 바꾸기, 콘텐츠 등급 설문뿐이고, 그 세션의 사용자 말에 그 건이 있으면 다시 묻지 않는다."

## 3. 10절: 선행 게임의 "첫 5분"은 대부분 확인할 수 없다 (2026-12-29)

- 무슨 일: 게임을 직접 할 수 없고 영상을 보는 것은 비싸서, 첫 5분과 인게임 HUD 칸이 대부분 "미확인"이나 설명글 추정으로 남았다.
- 고칠 문장 (10절 선행 게임 항목): "첫 5분과 인게임 화면은 설명글, 위키, 게임 페이지로 추정하고 추정이라고 적는다. 영상 확인은 UI나 연출을 만들기 직전에 2~3개만 한다."

## 7. 3절·7절: 플레이 테스트에서 걸린 엔진 동작 세 가지 (2026-12-29)

- 무슨 일: (1) `Humanoid.Jump = true`와 `Humanoid:Move`를 `PreSimulation`이나 `PostSimulation`에서 쓰면 무시됐다. `RenderStepped`나 `PreAnimation`에서는 먹고, `Humanoid:ChangeState(Jumping)`과 속도 쓰기는 언제든 먹는다. 하위 에이전트가 짠 점프 버퍼와 측정 훅이 이 때문에 안 돌았다. (2) 플레이 중 `PlayerScripts`에 `PlayerModule`이 없어 `WaitForChild("PlayerModule")`이 끝없이 기다렸고, 테스트 스크립트가 60초 타임아웃으로 죽었다. (3) `execute_luau`(Server)에서 서비스 모듈을 `require`하면 게임이 쓰는 것과 다른 사본이 와서 상태가 비어 있다.
- 고칠 문장 (7절 엔진 주의나 3절 확인 방법에 추가): "코드로 캐릭터를 걷게 하거나 점프시킬 때 Humanoid 입력은 `RenderStepped`나 `PreAnimation`에서 쓴다. 물리 단계에서는 `ChangeState`와 속도만 쓴다." / "테스트 스크립트의 `WaitForChild`에는 늘 시간 제한을 준다. `PlayerModule`은 없을 수 있다." / "플레이 중 서버 상태는 테스트 훅이나 속성으로 읽는다. `execute_luau`에서 `require`한 모듈은 사본이라 상태가 없다."
