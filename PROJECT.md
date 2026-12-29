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
| GitHub 저장소 | `mondoo0520/crumble-climb` (공개) |
| 수치 | `ReplicatedStorage.Shared.Config` |
| 테스트 훅 | `ServerStorage.WT_Debug:Invoke(op, a, b)` (플레이 중 서버에서). op 목록은 계약서 7절 |

## 도구

- Lune 0.11.2 (독립 Luau 실행기, winget `Lune.Lune`): `%LOCALAPPDATA%\Microsoft\WinGet\Packages\Lune.Lune_Microsoft.Winget.Source_8wekyb3d8bbwe\lune.exe`. 새 셸에서는 `lune`으로도 된다. 실행: `lune run tools/test_tower.luau`.
- 순수 로직(도달 범위, 검증기, 구간 배치, 보상 계산)은 로컬에서 먼저 쓰고 Lune 테스트를 통과시킨 뒤 Studio에 넣는다.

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
| (아직 없음) | | | |

## 배운 것

- Studio 베타 기능은 게시 서버에서 안 돌 수 있다. Character Controller Library의 맞춤 능력은 베타 동안 승인받은 게임만 게시 서버에서 쓸 수 있다 (2026-12-29 기준).
