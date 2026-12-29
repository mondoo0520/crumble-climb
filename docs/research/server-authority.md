# 서버 권한(Server Authority)과 움직이는 장애물 조사

조사일 2026-12-29. 문서와 게시글만 읽었고 Studio에서 돌려 본 것은 없다. **[추론]**은 근거에서 끌어낸 판단, **[제보]**는 개발자 개인의 측정이나 신고, **미확인**은 못 찾은 것이다. SA는 Server Authority, CCL은 Character Controller Library를 줄인 말이다.

## 결론
- 첫 버전은 **SA를 끄고** 만든다. 대신 나중에 켤 수 있게 짠다 (4번 끝).
- 움직이는 발판은 서버가 정의(축, 폭, 주기, 위상)만 주고 **클라이언트가 서버 시계로 계산**한다. CFrame과 속도를 같이 넣는다.
- 서버 권한과 별개로 큰 위험이 하나 있다. **CCL 맞춤 능력은 베타 동안 신청해서 승인받은 게임만 게시 서버에서 쓸 수 있다** [D7]. 승인 전에는 대안 이동기가 필요하다.

## 출처
| 표시 | 주소 |
|---|---|
| D1 | https://create.roblox.com/docs/projects/server-authority |
| D2 | https://create.roblox.com/docs/projects/server-authority/techniques |
| D3 | 정식 출시 공지 (2026-07-09) https://devforum.roblox.com/t/4727993 |
| D4 | 개선 공지 (2026-12-16) https://devforum.roblox.com/t/5035614 |
| D5 | 기술 해설 (직원 글) https://devforum.roblox.com/t/4624565 |
| D6 | 대역폭 신고와 직원 답변 https://devforum.roblox.com/t/4728153 |
| D7 | CCL 맞춤 능력 베타, 61번 글 https://devforum.roblox.com/t/4863739/61 |
| SK | Studio 스킬 `rbx-server-authority` (Studio 0.748에서 측정했다고 적혀 있음) |
| BP | Studio 도구 `get_best_practices` (2026-12-15판) |
| R1 | https://create.roblox.com/docs/reference/engine/classes/BasePart |
| R2 | https://create.roblox.com/docs/reference/engine/classes/Workspace |
| R3 | https://create.roblox.com/docs/reference/engine/classes/WorldRoot |
| P1 | https://create.roblox.com/docs/physics/network-ownership |
| P2 | https://create.roblox.com/docs/scripting/security/network-ownership |
| P3 | https://create.roblox.com/docs/performance-optimization/improve |

## A. Server Authority

### 1. 켜는 방법과 달라지는 것
- **켜기**: `Workspace.AuthorityMode = Server`. 그러면 `NextGenerationReplication`, `PlayerScriptsUseInputActionSystem`, `SignalBehavior = Deferred`, `UseFixedSimulation`, `StreamingEnabled`가 같이 켜진다 [D1][D3].
- **누가**: 안내가 엇갈린다. SK는 Edit에서 스크립트로 바꿔 보고 실패하면 사용자가 속성 창에서 바꾸라고 하고, BP는 처음부터 사용자에게 부탁하라고 한다. 딸린 설정은 `NotScriptable`이거나 쓰기 보안이 걸려 있어 따로 못 바꾼다 [R2]. 실행 중에 바꿀 수 있는지는 미확인.
- **상태**: 2026-07-09부터 정식이고 선택제다 [D3]. 보안 문서 [P2]에는 아직 베타라고 남아 있는데 공지가 더 새롭다.

| 기존 방식 | 켜면 |
|---|---|
| 클라이언트가 소유한 캐릭터 | 클라이언트 소유권이 없다. LocalScript가 `WalkSpeed`나 속도를 바꾸면 서버가 되돌린다 [D1][SK] |
| RemoteEvent | 계속 쓴다. 속성 복제와 순서가 맞지 않고, 시뮬레이션 안에서 `Fire*`를 부르면 오류다 [D1][SK] |
| Touched | 쓸 수 있다. 서버와 클라이언트 양쪽에 연결하고 결과는 속성에 적는다 [SK] |
| `PivotTo` 순간이동 | 시뮬레이션 안에서도 된다 (`simulationAccess` 표시 있음, [PVInstance](https://create.roblox.com/docs/reference/engine/classes/PVInstance)). 서버만 부르면 클라이언트는 왕복 시간만큼 늦게 보정된다 [SK] |
| TweenService + Anchored | Anchored 파트는 자동 예측 대상이 아니다 [SK]. 트윈은 되감기와 함께 돌지 않으므로 `time()`으로 계산하는 식으로 바꾼다 [D1, 추론] |

- `BindToSimulation` 기본 주기는 자료가 다르다. [열거형 문서](https://create.roblox.com/docs/reference/engine/enums/StepFrequency)는 60Hz, SK 측정은 30Hz. **항상 직접 적는다.**

### 2. 켠 상태에서 요소별로 지킬 것
| 요소 | 지킬 것 |
|---|---|
| (가) 파트 수백 개 생성과 삭제 | 일반 서버 스크립트에서 한다. 시뮬레이션 안에서는 `Destroy`와 기존 인스턴스의 `Parent` 변경이 오류다 [D1]. 클라이언트 물리와 재계산은 스트리밍된 구역에서만 돈다 ([스트리밍](https://create.roblox.com/docs/workspace/streaming)). 층마다 Model 하나로 묶고, 순간이동 전에 `RequestStreamAroundAsync`로 미리 부른다 [추론] |
| (나) 싣고 가는 발판 | 공용 시뮬레이션에서 `time()`으로 CFrame을 계산하고 클라이언트에서 `SetPredictionMode(part, On)`을 건다 [D1][SK]. **발판만 가고 사람은 남는다는 미해결 질문이 있다** [제보, https://devforum.roblox.com/t/4783921]. 공식 예제는 못 찾았다. 시험이 먼저다 |
| (다) 사라지는 발판 | `CanCollide`는 시뮬레이션 안에서 쓸 수 있고 `Transparency`는 오류다 [R1][SK]. 충돌은 시뮬레이션에서, 투명도는 `RenderStepped`에서 바꾼다 |
| (라) 층 통과, 위험물 | 위험물 판정과 순간이동은 공용 시뮬레이션에 둔다. `GetPartBoundsInBox`, `Raycast`를 쓸 수 있다 [R3]. 층 통과와 보상은 되돌리면 보기 나쁘므로 서버에서만 확정한다 [SK] |
| (마) 무너짐 연출 | 서버는 `CanCollide`를 끄고 지우기만 한다. 조각은 클라이언트가 Anchored 파트를 직접 움직여 그린다. 클라이언트에만 있는 Unanchored 파트가 자동 예측에 걸려 제자리로 돌아가는 문제를 직원이 인정했다 [D5, 142번 글] |
| (바) 플레이어 충돌 끄기 | 충돌 그룹 하나로 끝난다. 끈 상태와 같다 ([문서 예제](https://create.roblox.com/docs/workspace/collisions#disable-character-collisions)). 플레이어끼리 부딪쳐서 나는 예측 실패도 사라진다 [추론] |

이동기 상태(남은 점프, 대시 재사용 시각)는 HumanoidRootPart 속성에 둔다. Player에 적으면 되감기지 않는다 [SK].

### 3. 비용과 제한 (16명, 폰)
- **대역폭**: 물리 복제가 15Hz에서 60Hz로 올라 약 4배가 될 수 있다 [D4, 6번 글]. 12명 게임에서 평소 약 100KB/s, 튀면 200KB/s 이상 [D6, 제보]. 한 명당 2~10KB/s, 옛 방식은 0.5~2KB/s [D6, 제보]. 나머지 15명에 곱하면 30~150KB/s 대 7.5~30KB/s다 [추론].
- **조절** (16명 폰 기준 공식 권장 수치는 미확인): `Workspace.ReplicationFrequency`(15/30/60Hz)와 `ReplicationThroughput`(50/100/200KB/s) [D4, 6번 글].
- **되감기**: 지연 100ms에서 한 번 틀리면 물리를 평소의 약 6.25배 돌린다 [D5]. 기기가 못 버티면 엔진이 입력을 일부러 늦춘다 [D4].
- **폰**: 옮긴 스포츠 게임이 폰에서 평균 25FPS였다 [D6, 제보, 8월]. 그 뒤 12월 16일에 재계산 성능이 개선됐다 [D4]. 개선 뒤 폰 수치는 미확인.
- **최근 회귀**: 서버의 순간이동이 클라이언트에 반영되지 않던 버그(11월 말 수정, https://devforum.roblox.com/t/5004054), 폰에서 캐릭터가 밀리고 점프가 반복되던 버그(12월 17일 되돌림, https://devforum.roblox.com/t/5010795).
- **제한**: 속성은 인스턴스당 64개, 이름과 문자열 값은 50자까지 [D1]. 전체 1,024바이트를 넘어도 오류가 난다 [제보, https://devforum.roblox.com/t/4608715]. Animator당 동시 재생 8개 [D3]. VR 손동작 미지원 [D1].

### 4. 결론: 첫 버전에서는 켜지 않는다
1. 이 게임의 중심인 "실려 가는 발판"이 SA에서 되는지 공식 예제가 없고 안 된다는 질문만 있다.
2. 주 기기가 폰인데 비용이 폰에서 가장 크고, 폰과 순간이동 관련 회귀가 11월 말과 12월 중순에 있었다.
3. 플레이어끼리 부딪치지도 싸우지도 않는다. 치트 피해는 순위와 보상에 몰리므로 서버 검사로 상당 부분 줄인다 [추론]. 직원도 모든 게임에 맞는 기능은 아니라고 했다 [D3, 22번 글].

반대 근거: CCL 베타 팀은 맞춤 능력을 SA 위에서 만들기를 강하게 권한다 [D7]. **CCL 맞춤 능력을 쓰기로 정하면 이 결론을 9번 시험으로 다시 본다.**

**끌 때 서버의 최소 검사** (수치는 출발값이고 전부 [추론]. 정상 플레이를 재서 맞춘다)
| 검사 | 방법 |
|---|---|
| 층 순서 | 서버가 초당 10번 위치를 보고 "현재 층 + 1"만 인정한다. 클라이언트의 통과 신고는 받지 않는다 |
| 층당 최소 시간 | 구간의 `hops` 길이 ÷ 최고 이동 속도 × 0.6보다 빠르면 기록과 보상을 보류한다 |
| 위치 급변 | 수평 속도를 여유 있는 누적 방식으로 본다. 넘으면 마지막 정상 위치로 돌린다 |
| 체공 | 발밑에 아무것도 없이 오래 떠 있거나 계속 오르면 의심 점수를 올린다 |
| 값 확인 | 위치와 속도의 NaN, 무한대, 탑 바깥 범위를 거른다 |
| 예외 | 서버가 순간이동시킨 직후 1초, 튕김 발판, 대시, 움직이는 발판 |
| 걸렸을 때 | 바로 추방하지 않는다. 되돌리기 → 그 판 기록 무효 → 순위표 제외 순서 |

- 문서도 지연이 심한 정상 플레이어가 걸릴 수 있다며 누적 방식, 수평면 투영, 순간이동 예외를 권한다 [P2].
- **한계**: 허용치 안의 속도 조작, 벽 통과, 위험물 무시, 자동 조작은 못 막는다. 클라이언트는 자기 캐릭터의 위치와 Touched를 마음대로 보낼 수 있다 [P1][P2].

**나중에 켤 수 있게**: 입력은 Input Action System만 쓴다. 이동과 장애물 계산은 "시각을 받아 결과를 내는" 공용 모듈로 짠다. `SignalBehavior = Deferred`와 `StreamingEnabled`는 처음부터 켠다. `NextGenerationReplication`만 따로 켜지는 않는다. SA 없이 켜면 서버의 순간이동이 되돌려진다는 신고가 열려 있다 [제보, https://devforum.roblox.com/t/4779616].

## B. 움직이는 장애물

### 5. 실려 가는 발판과 회전 막대
| | (가) 서버가 CFrame 변경 | (나) 클라이언트가 서버 시계로 계산 | (다) 물리 제약 |
|---|---|---|---|
| 실려 가나 | CFrame만으로는 미끄러진다 [제보, https://devforum.roblox.com/t/2873727]. 속도도 넣어야 한다 | 속도를 같이 넣으면 된다 [제보, https://devforum.roblox.com/t/4213098] | 된다. 공식 사례도 회전 발판에 힌지를 썼다 ([Duvall Drive](https://create.roblox.com/docs/resources/the-mystery-of-duvall-drive/develop-a-moving-world)) |
| 끊김 | 있다. CFrame 변경은 보간 없이 전달된다 [직원, https://devforum.roblox.com/t/1969046] | 없다. 매 프레임 자기 기기에서 계산한다 | 적다. 소유권이 바뀔 때 흔들릴 수 있다 [추론] |
| 복제 비용 | 매 프레임 전원에게 [P3] | 정의 한 번 | 물리 복제가 계속 든다 |
| 치트 여지 | 발판은 안전하지만 캐릭터는 어차피 클라이언트 소유 | 자기 화면의 발판을 멈출 수 있다. 남에게는 영향 없다 | Unanchored 파트의 소유권을 가져가 조작할 수 있다 [P1] |
| 모두 같은 위상 | 된다 | 된다. 시계 오차만큼만 다르다 | 시간이 지나면 어긋날 수 있다 [추론] |
| SA를 켜면 | 왕복 시간만큼 늦다 | `time()`으로 바꿔 공용 시뮬레이션에 넣고 예측을 강제한다 | 자동 예측되지만 재계산 비용이 는다 |

**권장: (나).** 만드는 법:
1. 서버는 층 Model에 축, 폭, 주기, 위상, 시작 시각을 속성으로 적고 CollectionService 태그를 단다. 스트리밍으로 나갔다 들어올 수 있으므로 태그 추가와 제거 신호로 등록하고 푼다.
2. 클라이언트는 `PreSimulation`에서 `t = GetServerTimeNow() - 시작 시각`으로 CFrame을 구한다. 이 시계는 뒤로 가지 않는다 [R2].
3. 같은 식을 미분해 `AssemblyLinearVelocity`를, 회전 막대는 `AssemblyAngularVelocity`를 넣는다. 위치 차이를 나누는 것보다 프레임 흔들림에 강하다 [추론].
4. 가까운 층의 장애물만 돌린다.

**Anchored 파트에 속도 주기가 지금도 되나**: 된다고 본다. 옛 `Velocity` 문서가 Anchored 파트를 컨베이어처럼 만든다고 설명하고, 대체 속성으로 `AssemblyLinearVelocity`를 가리킨다 [R1]. 확인할 것 둘:
- 문서는 **서버 소유 파트의 속도를 클라이언트가 바꾸면 효과가 없다**고 하고 [R1], Anchored 파트는 늘 서버 소유다 [P1]. 반면 클라이언트에서 된다는 제보가 있다 (위 4213098). 안 되면 클라이언트가 정의를 보고 **발판을 직접 만든다**.
- CCL의 바탕인 ControllerManager는 움직이는 발판을 아직 지원하지 않는다는 직원 답변이 2026년 4월에 인용됐다 (https://devforum.roblox.com/t/4565267/21). 지금 상태는 미확인.

발판에서 점프할 때 발판 속도가 이어지는지도 재야 한다. 옛 Humanoid는 서버 소유 발판의 속도를 캐릭터 속도에 넣지 않는다 [직원, https://devforum.roblox.com/t/1839144].

### 6. 사라지는 발판과 레이저
- (나)와 같은 시계로 `위상 = (t / 주기 + 시작 위상) % 1`을 구해 켜짐과 꺼짐을 정한다. 서버는 정의만 준다. 상태가 바뀔 때만 속성을 쓴다. 꺼지기 전 예고 구간도 같은 식에서 뽑는다. SA를 켜면 시계를 `time()`으로 바꾸고 충돌 전환과 레이저 판정을 공용 시뮬레이션에 넣는다.
- 레이저는 클라이언트가 자기 캐릭터만 검사하고 바로 층 시작점으로 옮긴 뒤 서버에 알린다. 반응이 즉시라 폰에서 억울함이 적다. 신고를 안 하는 치트는 층당 최소 시간으로만 걸린다 [추론].
- 무너짐은 서버가 `무너질 시각`을 미리 알리고, 흔들림은 클라이언트가, 충돌 끄기와 삭제는 서버가 한다. 삭제는 여러 프레임에 나눈다 [P3의 분산 권고를 적용].

## C. 그 밖의 권장 기능

### 7. 항목별 요약 (출처 BP, 다른 것은 따로 표시)
| 항목 | 쓸 API | 대체되는 것 | 주의 |
|---|---|---|---|
| Server Authority | `AuthorityMode`, `BindToSimulation`, `SetPredictionMode` | `SetNetworkOwner` 치트 방지, 속도 검사 | 첫 버전은 끈다. 4번의 서버 검사로 대신한다 |
| Input Action System | `InputContext`, `InputAction`, `InputBinding` | `ContextActionService`, 이동용 `InputBegan` | `KeyCode`가 있는 바인딩은 `UIButton`을 무시한다. 터치 버튼은 바인딩을 따로 둔다 |
| Presence | `Player.Presence == Connected` | `PlayerAdded`에서 바로 시작, 로딩 완료 리모트 | 에셋과 스트리밍은 기다려 주지 않는다. 캐릭터가 늦게 올 수 있어 둘 다 기다린다 |
| Audio API | `AudioPlayer`, `Wire`, `AudioEmitter`, `AudioDeviceOutput` | `Sound`, `SoundGroup` | 3D 소리는 `SoundService.DefaultListenerLocation`이 있어야 들린다. `AssetId`가 아니라 `Asset` |
| 입력 기기 | `UserInputService.PreferredInput` | `TouchEnabled`, `LastInputType` | 바뀔 때 신호를 받아 다시 그린다 |
| 순위표 | `OrderedDataStore`, Creator Hub 등록 | 직접 만든 전체 순위판, 친구별 `GetAsync` | 점수는 정수 하나. 기본 순위 탭은 게임당 하나이고 게시와 사용자 등록이 필요하다 |
| 저장 키 (베타) | `"User_" .. UserId` | 이름이나 임의 ID 키 | `UpdateAsync`의 두 번째 반환값으로 `{UserId}`를 계속 돌려줘야 지워지지 않는다. 자동 삭제는 사용자가 템플릿을 등록해야 돈다 |
| Procedural Models | `ProceduralModel`, `Generator` | 일회용 배치 루프 | 광장의 계단과 난간에 맞다. 탑은 검증과 재추첨이 필요해 직접 조립이 낫다 [추론] |
| SLIM (베타) | `Model.LevelOfDetail = SLIM` | `StreamingMesh`, 멀면 사라지는 모델 | 게시와 Team Create가 필요하다. 실행 중에 바뀌는 모델은 빼라고 하므로 광장과 배경에만 쓴다 |
| CCL | `waitForAbilityManager`, `AbilityManager:AddAbility` | `WalkSpeed` 조작, `ChangeState` 편법 | 맞춤 능력은 베타이고 게시 서버는 신청제 [D7]. `SignalBehavior = Deferred`가 필수다 (D7의 첫 글) |
| Avatar Joint Upgrade | `AnimationConstraint` | `Motor6D` C0/C1 수정 | 2027-02-18부터 모든 R15에 강제된다. 처음부터 맞춘다 |
| Party API | `Player.PartyId` (서버에서만) | 친구 목록으로 묶기 | 파티를 같은 출발 자리에 세울 때만 쓴다 |
| 유료 무작위 상품 | `PolicyService` | 확인 없는 뽑기 | 팔 때만 해당. 확률을 숫자로 보인다 |

참고: Studio의 [Platformer 템플릿](https://create.roblox.com/docs/resources/templates#platformer)에 이단 점프, 대시, 움직이는 발판, 탑 코스가 들어 있다. 발판 구현을 먼저 열어 본다. 어떤 방식인지는 미확인.

### 8. 열어야 할 스킬
| 스킬 | 언제 |
|---|---|
| `rbx-input-action-system` | 대시 버튼과 조작을 만들기 전 |
| `rbx-server-authority` | SA 시험 때, 나중에 켤 때 |
| `rbx-network-simulator` | 발판과 이동기를 지연 환경에서 볼 때 |
| `rbx-device-simulator-lua` | HUD를 폰, 태블릿, PC에서 볼 때 |
| `rbx-convert-to-streaming` | 스트리밍을 켠 뒤 파트가 없다는 오류가 날 때 |
| `rbx-perf-profiling`, `rbx-scene-analysis`, `rbx-luau-heap-profiling` | 탑 조립 뒤, 라운드를 여러 번 돌린 뒤, 메모리가 늘 때 |
| `rbx-unit-test`, `rbx-debug` | 탑 검증기와 위상 계산 시험, 출력만으로 원인을 못 찾을 때 |
| `rbx-instrument-analytics`, `rbx-configs-experimentation` | 층별 이탈 기록, 게시 뒤 난이도 조절 |
| `rbx-open-cloud-usage`, `rbx-permissions`, `rbx-process-receipt-misuse` | 상품과 배지를 만들 때, 권한 오류, 구매 점검 |

### 9. Studio에서 먼저 시험할 것
1. **실려 가는 발판 (SA 끔)**: 왕복 발판과 회전판에 30초 서 있는다. 발판 위의 상대 위치가 0.5스터드 안이면 통과. 복제된 파트와 클라이언트가 만든 파트, 기본 Humanoid와 CCL을 각각 해 본다.
2. **두 화면 일치**: 2인 테스트에 지연 150ms를 건다. 같은 순간 두 클라이언트의 발판 위치 차이가 0.5스터드 안이고, 스트리밍으로 나갔다 와도 맞으면 통과.
3. **순간이동과 검사**: 지연 150ms에서 위험물에 20번 닿는다. 되돌아가거나 치트로 잘못 걸리는 일이 0번이면 통과.
4. **탑 교체**: 1,600개를 만들고 지우기를 10번 한다. 눈에 띄는 멈춤이 없고 인스턴스 수와 메모리가 처음 수준으로 돌아오면 통과.
5. **SA 짧은 시험 (사본 플레이스)**: 1번 발판을 `time()`과 강제 예측으로 바꾼다. 실려 가고, 지연 150ms에서 눈에 띄는 튐이 없고, 실제 폰에서 `Input Latency`가 0 근처(Ctrl+Shift+F6, 폰에서 여는 법은 미확인)면 "켜는 쪽"을 다시 검토한다.

## 미확인 모음
SA에서 Anchored 발판이 사람을 싣는지와 공식 예제, CCL의 움직이는 발판 지원 여부. 클라이언트가 복제된 Anchored 파트에 넣은 속도가 실제로 먹는지 (문서와 제보가 다르다). 16명 폰 기준 SA 공식 수치, 12월 개선 뒤의 폰 프레임, CCL 맞춤 능력 게시 승인에 걸리는 시간
