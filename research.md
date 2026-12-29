# 오비·플랫포머 조사 메모

계획서(`PLAN.md`)의 근거 숫자를 모은 메모다. 모든 숫자는 **2026-12-29**에 본 값이고, 동시 접속은 그 순간의 값이라 시간대에 따라 달라진다. 남의 글은 옮기지 않고 요약했다.

## 0. 출처

| 기호 | 출처 | 어떻게 봤나 |
|---|---|---|
| S1 | Roblox 차트 "오비 및 플랫폼 급상승" (한국어 화면) https://www.roblox.com/ko/charts/trending-in-obby-and-platformer | 페이지를 직접 읽음 |
| S2 | ROLearn 장르 페이지, 실시간 동접 상위 48 (Roblox 공개 데이터, 약 5분 갱신이라고 적혀 있음) https://rolearn.dev/genres/obby-platformer/ | 직접 읽음 |
| S3 | Roblox 게임 정보 API `https://games.roblox.com/v1/games?universeIds=<id,...>` (출시일, 방문, 동접, 서버 인원, 장르, 설명) | 직접 호출 |
| S4 | Roblox 게임패스 API `https://apis.roblox.com/game-passes/v1/universes/<id>/game-passes?passView=Full&pageSize=100` | 직접 호출 |
| S5 | Roblox 검색 API `https://apis.roblox.com/search-api/omni-search?searchQuery=<검색어>&sessionId=<아무 값>&pageType=all` (동접, 좋아요·싫어요 수) | 직접 호출 |
| S6 | ROLearn 게임 페이지 https://rolearn.dev/games/10308844888/ (Board of Hell, 최근 7일 최고 동접) | 직접 읽음 |
| S7 | Roblox 2026년 3분기 실적 기사 https://gamesbeat.com/?p=337945 | 검색 결과 요약으로 봄 |
| S8 | 장르 개편 공지 https://devforum.roblox.com/t/introducing-improved-genres-and-new-subgenres/3173148 , 장르 문서 https://create.roblox.com/docs/production/publishing/experience-genres | 검색 결과 요약으로 봄 |
| S9 | Tower of Hell 위키 https://tower-of-hell.fandom.com/ , https://obbywiki.com/wiki/Tower_of_Hell | 검색 결과 요약으로 봄 |
| S10 | Creator Hub 문서 (Context7 `/roblox/creator-docs`): `characters/character-controller-library/custom-abilities.md`, `projects/server-authority/index.md` | 문서 발췌를 직접 읽음 |
| S11 | Roblox 게임 페이지 화면 3개 (Board of Hell, TROLL Hug Tower, Bibi & Didi Obby) | 화면을 직접 봄 |

좋아요 비율은 S2의 표시값이거나, S5의 좋아요÷(좋아요+싫어요)로 직접 계산한 값이다.

## 1. 시장

### 1.1 플랫폼
- 2026년 3분기 일일 이용자 평균 1억 3,800만 명 (전년 대비 -9%, 전 분기 대비 약 +12%), 예약 매출 17억 달러 (전년 대비 -12%). 나이 확인을 마친 일일 이용자 중 18세 이상이 29%. (S7)
- 기기별 비중: 미확인.

### 1.2 장르 규모 (S2)
- 오비·플랫포머 장르 실시간 상위 48개의 동접 합계는 약 26만 2천 명 (목록의 값을 직접 더함).
- 1위가 1만 9천 명이고 48위가 2,400명이다. 독주하는 게임이 없고 중간 크기 게임이 많다.
- 공식 하위 장르는 Classic Obby, Runner, Tower Obby 세 개다. (S8)
- 장르 표시가 다른 곳으로 된 관련 게임도 있다: Escape Running Head (Survival, 8.0K), 현실적인 파쿠르 (Simulation, 9.8K), PARKOUR Reborn (Adventure, 2.2K). (S3, S5)

### 1.3 상위 48개의 갈래 (S2 목록을 이름과 설명으로 직접 분류)

| 갈래 | 개수 | 예 |
|---|---|---|
| 탑·등반류 (이름에 Tower/Climb/Mount 또는 하위 장르 Tower Obby) | 22 | Tower of Hell, TROLL Hug Tower, Climb Keyboard Dumpling Tower |
| 그중 트롤·방해형 (다른 플레이어를 잡고 던지고 때림. 유리 다리 1개 포함) | 11 | TROLL Hug Tower, Troll Grab Tower, Anime Slap Tower |
| 협동·팀워크 오비 | 11 | Team School Breakout, Fart Together, Bibi & Didi Obby, Monke Duo |
| 한 줄 장치 오비 (작아진다, 매달린다, 탈것을 탄다) | 약 7 | obby but you shrink every stage, HANG OR FALL, DONT SPLASH |
| 무작위 조립·라운드형 | 3 | Tower of Hell, Board Of Hell, Kart Of Hell |
| 이야기형 탈출 오비 | 3 | BARRY'S PRISON RUN, GREAT SCHOOL BREAKOUT |
| 난이도 차트 | 2 | Spiral Difficulty Chart Obby, Lava Rising Difficulty Chart Tower |
| 이동 기술 중심 | 2 | Nullscape, Ninja Challenge |

갈래는 서로 겹친다 (예: 팀워크 의상 타워는 탑이면서 협동).

### 1.4 교체 속도 (S2, S3)
- 상위 48개 중 **27개(56%)가 2026년에 만들어졌다.** 24개는 API의 생성일로 확인했고, 3개(Chat is Back, Fart To Ride, Jupiter Incident Prison Run)는 API가 정보를 주지 않아 ID 순서로 추정했다.
- 2025년 생성 7개, 2024년 이전 14개.
- 출시 뒤 빠르게 오른 예 (생성일 → 2026-12-29):

| 게임 | 생성일 | 지난 날 | 누적 방문 | 동접 | 좋아요 |
|---|---|---|---|---|---|
| HANG OR FALL | 2026-12-07 | 22일 | 2,293만 | 8.9K | 72% |
| 현실적인 파쿠르 (장르 표시는 Simulation) | 2026-12-14 | 15일 | 399만 | 9.8K | 69% |
| Monke Duo (1-2 Player Obby) | 2026-12-03 | 26일 | 664만 | 2.4K | 90% |
| Lava Rising Difficulty Chart Tower | 2026-11-29 | 30일 | 238만 | 4.6K | 65% |
| Fart Together | 2026-11-04 | 55일 | 1,417만 | 3.4K | 93% |
| DONT SPLASH | 2026-10-17 | 73일 | 4억 4,290만 | 5.9K | 84% |
| Bibi & Didi Obby | 2026-10-03 | 87일 | 4,717만 | 2.3K | 89% |
| Grapple Cart Obby | 2026-08-26 | 125일 | 6,323만 | 2.0K | 92% |
| TROLL Hug Tower | 2026-07-07 | 175일 | 3억 2,921만 | 9.9K | 85% |
| Climb Keyboard Dumpling Tower | 2026-06-15 | 197일 | 6,375만 | 9.3K | 73% |
| Board Of Hell | 2026-06-11 | 201일 | 8,582만 | 12.8K | 83% |

### 1.5 한국어 화면에서 본 것 (S1, S5)
- 한국어 급상승 목록 29개 안에 한국 제작자의 탑 게임이 여럿 있다. 동접은 90~600명, 좋아요는 40~58%다.

| 게임 (한국어 이름) | 제작 | 동접 | 좋아요 |
|---|---|---|---|
| 잼민이는 못 깨는 타워 | 수린 커뮤니티 | 564~594 | 56% |
| 급식들은 못 깨는 타워 | 수린 커뮤니티 | 111~147 | 40% |
| 빡종 하는 타워 | 김뉴비의 타워 그룹 | 147~156 | 50% |
| 더블 점프 타워 | 평학이네 | 85~92 | 58% |

- 해석(내 판단): 한국 이용자가 한국어 탑 게임을 찾아 하지만 평가는 낮다. 품질이 좋은 한국어 탑 게임이 들어갈 자리가 있다.

## 2. 선행 게임 숫자 (S2, S3, S5)

| 게임 | 생성일 | 누적 방문 | 동접 | 좋아요 | 서버 인원 | 설명에서 읽은 핵심 |
|---|---|---|---|---|---|---|
| Tower of Hell | 2018-06-18 | 297억 | 18.9K | 74% | 20 | 체크포인트 없는 무작위 탑, 먼저 정상에 닿기 |
| BARRY'S PRISON RUN | 2022-02-02 | 48.8억 | 16.3K | 61% | 12 | 1인칭 권장 감옥 탈출 오비 |
| obby but you shrink every stage | 2022-12-27 | 6,075만 | 16.2K | 66% | 16 | 단계마다 작아진다, 200단계, 12월 26일에 30단계 추가 |
| Board Of Hell | 2026-06-11 | 8,582만 | 12.8K | 83% | 10 | 보드를 타고 무작위 30단계를 먼저 깨기 |
| Kart Of Hell | 2026-03-29 | 1억 436만 | 2.8K | 77% | 10 | 같은 형식의 카트판 |
| TROLL Hug Tower | 2026-07-07 | 3억 2,921만 | 9.9K | 85% | 20 | 탑을 오르며 남을 잡아 용암에 던진다 |
| Climb Keyboard Dumpling Tower | 2026-06-15 | 6,375만 | 9.3K | 73% | 50 | 키보드 소리(ASMR) 탑, 튀는 만두를 피해 숨기 |
| HANG OR FALL | 2026-12-07 | 2,293만 | 8.9K | 72% | 10 | 파이프에 매달려 이동, 소리를 듣는 괴물, 1~6인 |
| DONT SPLASH | 2026-10-17 | 4억 4,290만 | 5.9K | 84% | 10 | Steam 게임의 비공식 팬 제작이라고 스스로 밝힘 |
| Nullscape | 2025-04-30 | 1억 1,258만 | 3.8K | 94% | 30 | 적을 피하며 수집하는 아케이드 플랫포머, PC 권장, 알파 |
| Grapple Cart Obby | 2026-08-26 | 6,323만 | 2.0K | 92% | 25 | 1~2인, 갈고리와 카트 (설명 비어 있음) |
| Bibi & Didi Obby | 2026-10-03 | 4,717만 | 2.3K | 89% | 14 | 끈으로 이어진 1~3인 협동, 코인으로 스킨과 펫 |
| Monke Duo | 2026-12-03 | 664만 | 2.4K | 90% | 15 | 끈으로 이어진 1~2인 등반 |
| Chained [2 Player Obby] | 2024-07-04 | 4억 5,959만 | 1.5K | 83% | 15 | 사슬로 묶인 2인 오비 |
| Spiral Difficulty Chart Obby | 2026-01-20 | 1억 1,652만 | 3.5K | 80% | 15 | 260단계, 갈수록 어려움 |
| Lava Rising Difficulty Chart Tower | 2026-11-29 | 238만 | 4.6K | 65% | 40 | 용암이 차오르는 10층 탑 |

### 2.1 식었거나 멈춘 게임 (S3, S5)

| 게임 | 생성일 | 누적 방문 | 지금 동접 | 좋아요 | 메모 |
|---|---|---|---|---|---|
| Obby But You're On a Bike | 2023-07-25 | 19.6억 | 422 | 76% | 고정 단계형, 자전거. 지금도 업데이트함 |
| STEEP STEPS | 2022-11-19 | 1.7억 | 30 | 67% | 마지막 업데이트 2026-02-25 |
| Speed Run 4 | 2014-10-20 | 17.6억 | 571 | 74% | 30단계 고정 |
| Mega Easy Obby | 2019-08-03 | 17.3억 | 50 | 80% | 825단계, 마지막 업데이트 2024-01-03 |
| Tower of Misery | 2020-04-28 | 40.5억 | 314~357 | 78% | Tower of Hell 형식을 따른 팬 제작이라고 스스로 밝힘 |
| Flood Escape 2 | (미확인) | (미확인) | 284 | 82% | 물이 차오르는 탈출 |
| Only Up 류 | (미확인) | (미확인) | 23~28 | 약 75% | 검색 상위 두 개 기준 |

### 2.2 쫓기는 방식과 이동 변주의 좋아요 비교 (S5)

| 쫓기거나 무너지는 탑 | 동접 | 좋아요 | | 이동 방식을 바꾼 탑 | 동접 | 좋아요 |
|---|---|---|---|---|---|---|
| Lava Rising Tower | 1,811 | 62% | | Glide Tower | 726 | 93% (좋아요 102만) |
| TOH but with rising lava | 303 | 45% | | Double Jump Troll Tower | 171 | 95% |
| Collapsing Tower | 419 | 50% | | No Jumping Tower | 196 | 92% |
| Collapsed Tower | 563 | 77% | | Gear Slap Tower | 2,025 | 95% |

- 해석(내 판단): 쫓기는 장치만 붙인 탑은 평가가 낮은 예가 많다. 탈락 뒤 기다리는 시간과 낮은 완성도가 원인일 수 있으나 직접 해 보지 못해 확인하지 못했다.

## 3. 수익화: 게임패스 가격 (S4, 단위 로벅스)

| 게임 | 패스 수 | 판매 중인 것 |
|---|---|---|
| Tower of Hell | 8 | 코인 2배 195, 치장 묶음 120~480 |
| Board Of Hell | 3 | 이단 점프 64, VIP 79, 중력 코일 48 |
| TROLL Hug Tower | 14 | 속도 코일 8, 점프 코일 99, 갈고리 299, 관리자 599~1,499, 연출 99 |
| obby but you shrink | 4 | 코일 119~199, 꼬리 효과 94 |
| Climb Keyboard Dumpling Tower | 29 | 코일 67~149, 갈고리 179, 무한 부활 299, VIP 499 |
| Chained | 21 | 사슬 치장 69~699, 중력 코일 99, 제트팩 699 |
| Nullscape | 5 | VIP 450, 이모트 100 |
| Bibi & Didi Obby | 14 | 무한 부활 369, 시작 묶음 79, VIP 499, 코인 2배 179, 전체 묶음 1,249 |
| Monke Duo | 1 | 무한 부활 149 |
| Grapple Cart Obby | 6 | 무한 부활 175, 카트 49~399 |
| Spiral Difficulty Chart Obby | 5 | 코일 99~299, 휴대 체크포인트 99, 용암 방패 99 |
| BARRY'S PRISON RUN | 41 | 무기와 장비 50~500, 묶음 2,000 |
| HANG OR FALL | 11 | 전체 강화 85, 현금 2배 59, 구조 밧줄 20, 치장 19~39 |

- 공통점: 이동 능력(코일, 이단 점프, 갈고리)을 파는 곳이 13개 중 7개다. 그다음이 부활·체크포인트, 재화 2배, VIP, 치장이다.
- 패스가 3개뿐인 Board Of Hell이 동접 12.8K다. 패스 수와 인기는 비례하지 않는다.
- 일회성 상품(단계 건너뛰기 등)의 가격은 공개 API로 보지 못했다: 미확인.

## 4. 퀄리티 관찰 (S3, S11)

- 상위 게임은 거의 다 최근 한 달 안에 업데이트했다 (S3의 수정일이 2026-12월). 크리스마스 행사를 Roblox 이벤트로 올린 곳이 많다.
- 게임 페이지에 영상 예고편이 있다 (Board Of Hell, Bibi & Didi). 한 줄 장치가 제목과 섬네일에서 바로 읽힌다.
- 화면은 단색 위주로 밝고 단순하다. 고급 그래픽이 아니라 읽기 쉬운 색과 큰 발판이다. TROLL Hug Tower는 기본 스터드 판 수준이다.
- Board Of Hell은 동작마다 화면에 짧은 글자 피드백이 뜬다 ("GRIND 0.8s" 같은 기록 표시).
- Bibi & Didi는 전용 캐릭터와 테마 배경(문, 등, 꽃)을 갖췄다. 좋아요 상위 협동 게임은 귀여운 캐릭터가 공통이다.
- 서버 인원은 10~40명이 대부분이다.
- 인게임 HUD 배치는 직접 보지 못했다: 미확인. 개발 중 UI 작업 전에 플레이 영상 2~3개로 확인한다.

## 5. Tower of Hell의 규칙 (S9)

- 여섯 구간짜리 무작위 탑을 8분 안에 오른다. 누가 정상에 닿을 때마다 시계가 빨라진다. 체크포인트가 없다.
- 탑을 깨서 얻는 재화로 그 라운드에만 쓰는 장비와 규칙 변경(모두에게 적용)을 산다. 재화는 로벅스로도 살 수 있다.
- 세부 수치(변경 종류 수, 가격 규칙)는 출처가 하나뿐이라 확인하지 못했다.

## 6. 엔진 기능 (S10)

- **Character Controller Library** (`@rbx/AvatarAbilities`): 능력을 `AbilityDefinition` 모듈로 정의하고 캐릭터의 `AbilityManager`에 `AddAbility`로 붙인다. 시작 조건(`StartsWhen`), 유지 조건(`RunsWhile`), 입력(`Input`), 시간 라벨(지속 시간, 재사용 대기)을 선언으로 적는다. 문서의 예제가 대시다 (바닥에 있을 때 누르면 0.2초 돌진, 1초 대기).
- **Server Authority**: 서버가 물리와 이동을 판정하고 클라이언트는 입력만 보내며 결과를 예측한다. 핵심 로직은 `RunService:BindToSimulation`에 묶은 공용 모듈로 서버와 클라이언트 양쪽에서 돌린다. 입력은 Input Action System을 써야 한다. 속도·비행 핵을 막는다. 문서는 경쟁 게임(슈팅, 레이싱, 스포츠, 전투)에 권한다.
- 벽 감지 센서가 있는지, 움직이는 발판이 예측 대상에서 어떻게 다뤄지는지는 보지 못했다: 미확인. 개발 첫 단계에서 문서 전문과 `get_best_practices`로 확인한다.

## 7. 확인하지 못한 것

1. 기기별 이용 비중, 장르의 재방문율과 세션 길이 기준값
2. 선행 게임의 첫 5분 흐름과 인게임 HUD (직접 플레이할 수 없고 영상도 보지 않았다)
3. 일회성 상품 가격과 실제 매출
4. 트롤 타워가 왜 유행하는지의 세부 (설명글만 봤다)
5. Tower of Hell의 보상 수치 세부
6. S7, S8, S9는 검색 결과 요약으로만 봤다
7. 동접은 한 시점 값이라 요일과 시간대 차이를 반영하지 못한다
