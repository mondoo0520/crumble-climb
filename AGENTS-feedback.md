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

## 3. 10절: 선행 게임의 "첫 5분"은 대부분 확인할 수 없다 (2026-12-29)

- 무슨 일: 게임을 직접 할 수 없고 영상을 보는 것은 비싸서, 첫 5분과 인게임 HUD 칸이 대부분 "미확인"이나 설명글 추정으로 남았다.
- 고칠 문장 (10절 선행 게임 항목): "첫 5분과 인게임 화면은 설명글, 위키, 게임 페이지로 추정하고 추정이라고 적는다. 영상 확인은 UI나 연출을 만들기 직전에 2~3개만 한다."
