# 와르르 타워 (Crumble Climb) 프로젝트 사실

이 게임만의 사실을 적는다. 공통 규칙은 `AGENTS.md` 1부, 설계는 `PLAN.md`, 파트 사이 약속은 `docs/CONTRACT.md`가 기준이다.

## 어디에 무엇이 있나

| 무엇 | 위치 |
|---|---|
| 플레이스 | Studio 이름 `CrumbleClimb`. placeId는 사용자가 첫 저장을 한 뒤에 적는다 |
| 계획서 | `PLAN.md` |
| 설계 계약서 | `docs/CONTRACT.md` |
| 조사 메모 | `research.md`(시장), `docs/research/movement.md`, `docs/research/server-authority.md` |
| 스크립트 사본 | `src/` (인스턴스 경로대로) |
| 로컬 테스트 | `tools/` (Lune으로 순수 로직을 돌린다) |
| GitHub 저장소 | `mondoo0520/crumble-climb` (공개) |
| 수치 | `ReplicatedStorage.Shared.Config` |
| 테스트 훅 | `ServerStorage.WT_Debug:Invoke(op, a, b)` (플레이 중 서버에서). op 목록은 계약서 7절 |

## 도구

- Lune 0.11.2 (독립 Luau 실행기, winget `Lune.Lune`): `C:\Users\<계정>\AppData\Local\Microsoft\WinGet\Packages\Lune.Lune_Microsoft.Winget.Source_8wekyb3d8bbwe\lune.exe`. 새 셸에서는 `lune`으로도 된다. 실행: `lune run tools/test_tower.luau`.
- 순수 로직(도달 범위, 검증기, 구간 배치, 보상 계산)은 로컬에서 먼저 쓰고 Lune 테스트를 통과시킨 뒤 Studio에 넣는다.

## 사용자가 정한 것

1. 게임을 한 번에 2~3개씩만 만든다. 이 게임은 2026-12-29에 개발 차례를 받았다.
2. 하위 에이전트는 Opus 5.6으로 돌린다.

## 리드가 정한 것 (이유는 계약서 9절)

1. 이동기는 Humanoid 기반으로 직접 구현한다. Character Controller Library는 쓰지 않는다.
2. Server Authority는 첫 버전에서 끈다.
3. 움직이는 장애물은 클라이언트가 서버 시계로 계산한다.
4. 층 통과는 서버가 위치를 보고 판정한다.

## 배운 것

- Studio 베타 기능은 게시 서버에서 안 돌 수 있다. Character Controller Library의 맞춤 능력은 베타 동안 승인받은 게임만 게시 서버에서 쓸 수 있다 (2026-12-29 기준).
