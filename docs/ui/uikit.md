# UI 키트 안내

배치의 기준은 `mockup.html`, 숫자는 `Config.Ui`, 색·글꼴·글자 크기는 `HUD.Tokens`에 있다. 모든 크기는 설계 픽셀이다. 화면 크기로 정한 배율 하나(`HUD.scaleFor`)가 두 층의 `UIScale`에 똑같이 들어간다. 배율은 844×390에서 1, 1024×768에서 1.21, 1920×1080에서 1.90이다.

## 층

| ScreenGui | 안전 영역 | 들어가는 것 |
|---|---|---|
| `WT_Hud` | `DeviceSafeInsets` | 띠, 미니 탑, 충전 표시, 알림. 상단 바의 가운데 빈 곳을 쓴다 |
| `WT_Windows` | `CoreUISafeInsets` | 창, 메뉴, 조작 카드. 상단 바 아래만 쓴다 |

## 창 등록하기

`HUD` 아래에 정해진 이름의 ModuleScript를 만들면 끝이다: `Shop`, `Attendance`, `ProfileCard` (`Result`, `Settings`는 있다). 모듈이 없으면 창도 메뉴 버튼도 생기지 않는다. 다른 이름은 `HUD.Windows`의 `NAMES`에 더한다.

```lua
--!strict
local Windows = require(script.Parent.Windows)

local Shop = {
	title = "상점",
	share = Vector2.new(0.6, 0.7), -- wanted share of the screen
	min = Vector2.new(700, 324),   -- design pixels, wins on small screens
}

function Shop.build(ctx: Windows.Context) end -- once, before the first opening
function Shop.onOpen(arg: any) end            -- optional, every opening
function Shop.onClose() end                   -- optional

return Shop
```

- 폰 가로에서 창이 쓸 수 있는 높이는 상단 바 58px 기준으로 324다. 창이 화면보다 크면 자동으로 줄어든다. 내용은 `ctx.body`에 맞춰 Scale로 놓거나 `kit.scroller`에 넣는다.
- `ctx`: `body`(내용 자리), `header`(제목과 닫기 버튼 사이, 오른쪽부터 채움. 상점의 코인 표시 자리), `kit`, `icons`, `tokens`, `profile`, `setTitle(text)`, `close()`, `isOpen()`.
- 여는 법: `HUD.open(name, arg)`. 오르는 중이거나 모듈이 없으면 `false`. 창은 한 번에 하나다. 닫기 버튼, Escape, 패드 B로 닫힌다. 탑에 들어가면 저절로 닫힌다.
- `profile.Changed`는 닫혀 있을 때도 온다. 창을 다시 그리기 전에 `ctx.isOpen()`을 본다.
- 목업의 권장 크기: 상점 `share (0.6, 0.7)`, `min (700, 324)`. 출석 `share (0.5, 0.55)`, `min (560, 270)`.

## 부품 (`ctx.kit`)

`props`는 만든 뒤 덮어쓸 속성 표다 (`Size`, `Position`, `LayoutOrder` 등).

| 함수 | 인자 | 돌려주는 것 |
|---|---|---|
| `button(parent, o)` | `text`, `onClick`, `quiet?`, `icon?`, `props?` | `root`, `setText`, `setEnabled` |
| `iconButton(parent, o)` | `icon`, `text`, `onClick`, `size?` | `root`, `setDot(on)` |
| `tabs(parent, o)` | `items = {{id, text, icon?}}`, `onPick(id)`, `props?` | `root`, `pick(id)`, `picked()`, `setDot(id, on)`. 처음 탭은 `pick`으로 고른다 |
| `card(parent, o)` | `name`, `line?`, `icon?`, `onClick?`, `props?` | `root`, `art`(그림 자리), `setName`, `setLine(text, color?)`, `setState("normal" / "on" / "off")` |
| `progress(parent, o?)` | `color?`, `height?`, `props?` | `root`, `set(0~1, instant?)` |
| `toggle(parent, o)` | `value`, `onChange(on)`, `props?` | `root`, `set(on)` |
| `slider(parent, o)` | `min`, `max`, `step`, `value`, `format(n)`, `onChange(n)`, `props?` | `root`, `set(n)` |
| `row(parent, o)` | `text`, `icon?`, `order?`, `rightWidth` | `root`, `right`(조작 부품 자리) |
| `panel(parent, props?)` | | 흰 판 |
| `hudPanel(parent, radius, props?)` | | 어두운 반투명 판 |
| `scroller(parent, props?)` | | 세로 스크롤 (내용 높이는 자동) |
| `label(parent, text, size, props?)` | | 글자. 크기는 `tokens.Text`에서 고른다 |
| `group`, `stack(parent, "row" / "column", gap, props?)` | | 투명 틀, 줄 세우기 |
| `dot(parent)` | | 빨간 "!" 점 (처음에는 숨김) |
| `number(n)`, `shortNumber(n)` | | `"1,240"`, `"12.3만"` |
| `make`, `round`, `outline`, `tween`, `pressable` | | 부품에 없는 것을 만들 때 |

아이콘은 `ctx.icons.draw(name, parent, size, color?)`: `coin`, `shop`, `calendar`, `gear`, `close`, `check`, `lock`, `jump`, `dash`, `wall`, `trail`, `land`, `bell`, `title`, `mouse`, `sound`, `music`, `sparkle`. 프레임으로 그리며 이미지 에셋은 없다.

## 상태 읽기 (`ctx.profile`)

`get()`(마지막 `ProfileSync`), `isSynced()`, `coins()`, `level()`, `owns(id)`, `hasTitle(id)`, `hasPass(key)`, `cosmetics()`(진열 순서대로), `nextCosmetic()`, `product(key)`(id가 0이면 `nil`), `defs(name)`, `canClaim()`, `stampIn()`(초), `set(key, value)`(설정). `Changed`는 `"sync"`, `"coins"`, `"level"`, `"settings"` 중 하나를 준다. 서버가 아무것도 안 보내도 기본값으로 돈다.

## 토큰

- 글꼴: Builder Sans (`Font.Strong` ExtraBold, `Font.Body` SemiBold). 한글은 어느 기본 글꼴을 골라도 엔진의 대체 글꼴로 나온다.
- 글자: `Tiny` 10, `Small` 12, `Body` 14, `Strong` 17, `Title` 20, `Clock` 24, `Hero` 30. 창 안의 글은 12 이상.
- 색: 창 `Cream`·`Card`, 글자 `Text`·`Soft`, 누르는 것 `Accent`, 켜짐·보유 `Mint`, 코인 `Gold`, 위험 `Red`. 어두운 판 위에서는 `...Light` 색을 쓴다.
- 모서리 8 / 12 / 18, 간격 4 / 8 / 14, 누르는 것의 최소 변 `Touch` 48 (배율 하한 0.92에서도 44px).

## 할 것과 하지 말 것

- 상태는 색에 글자나 표시를 더해 알린다 (착용 중은 체크, 지금 탭은 밑줄).
- 로벅스 칸은 `profile.product(key)`가 있을 때만 만든다. 구매 창은 그 칸을 눌렀을 때만 띄운다. 팝업은 없다.
- 오르는 중에는 가격과 구매 글자를 띄우지 않는다.
- 새 `UIScale`로 화면 크기를 맞추지 않는다. 배율은 하나다.
- 오른쪽 위(플레이어 목록), 왼쪽 위(버튼·채팅), 터치 스틱과 점프 버튼 자리는 비운다.

## 상점·출석·프로필 창

| 창 | `share` | `min` | 여는 곳 |
|---|---|---|---|
| `Shop` | (0.6, 0.7) | (640, 324) | 메뉴 "상점". `HUD.open("Shop", 탭 id)`로 탭을 골라 열 수도 있다 |
| `Attendance` | (0.5, 0.55) | (560, 270) | 메뉴 "출석" |
| `ProfileCard` | (0.33, 0.4) | (340, 250) | 메뉴 "내 정보" |

상점의 `min` 폭은 목업의 700 대신 640이다. PC에서 폭이 60%에 가까워진다.

새 부품 (`ctx.kit`)과 아이콘:

| 함수 | 인자 | 돌려주는 것 |
|---|---|---|
| `price(parent, size, props?)` | 글자 크기 | `root`, `set(text, coin, color?)`. `coin`이 true면 앞에 코인 아이콘 |
| `itemCard(parent, o)` | `name`, `onClick`, `props?` | `root`, `art`, `setLine(text, coin, color?)`, `setState(selected, on)`. 이름은 두 줄까지 접힌다. 크기는 격자가 정한다 |
| `swatch(parent, slot, look, thickness)` | `slot`은 `"trail"`, `"dash"`, `"land"`. `look`은 `Effects.Styles`의 한 줄 | 어두운 판 위의 효과 그림 |
| 아이콘 `person` | | 프로필 버튼 |

- 상점 격자는 PC와 태블릿 4열, 폰 가로 3열이다 (내용 자리의 가로세로 비가 2를 넘으면 3열). 카드는 탭을 처음 열 때 한 번 만들고 다시 쓴다.
- "입어 보기"는 창이 캐릭터를 가리므로 창을 1.3초 숨기고 효과를 두 번 보여 준 뒤 되돌린다.
- "특별" 탭과 패스 전용 치장은 `profile.product(key)`가 있을 때만 만든다. 로벅스 가격은 표의 예정가가 아니라 `GetProductInfoAsync`로 물은 값이고, 묻지 못하면 숫자 없이 "로벅스"만 적는다.
- 연결과 1초 타이머는 `onOpen`에서 만들고 `onClose`에서 끊는다.
- 창 모듈은 `debug(op, value)`를 내준다. `HUD.debug`가 op의 앞 글자(`shop`, `stamp`, `profile`)로 넘긴다.

## 확인용 훅 (Studio 전용)

창 op (창이 열려 있을 때만 된다): `"shopTab", 탭 id`(`trail`, `dash`, `land`, `bell`, `title`, `special`) / `"shopSelect", id` / `"shopAction"` / `"shopTry"` / `"shopState"` / `"stamp"` / `"stampState"` / `"profileState"`. "특별" 탭에서 `"shopAction"`은 실제 구매 창을 띄운다.


`Players.LocalPlayer.WT_UiDebug:Invoke(op, value)`: `"state"`, `"open"`(창 이름), `"close"`, `"toast"`(글), `"result"`, `"cards"`, `"bounds"`.
