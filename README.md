# 돈 스타브: 포켓 에디션 모드 (Android)

Play 스토어에서 산 **Don't Starve: Pocket Edition 1.19.22**에 모드 기능을 넣어 주는 PC 패처와,
휴대폰용으로 새로 만든 모드 모음입니다.

![지도에서 길게 눌러 자동 이동 (Map Travel)](docs/images/maptravel.gif)

- 게임 파일은 들어 있지 않습니다. 패처가 **여러분 휴대폰에 설치된 정품**을 PC로 가져와 고친 뒤 다시 설치합니다.
- 모드는 하나씩 골라 받을 수 있습니다. 새로 가져온 모드는 기존 모드에 **추가**됩니다.
- Klei Entertainment와 관계없는 비공식 프로젝트입니다.

## 목차
1. [준비물](#준비물)
2. [패처로 게임 고치기](#1-패처로-게임-고치기-처음-한-번)
3. [모드 받아서 넣기](#2-모드-받아서-넣기)
4. [모드 목록](#모드-목록)
5. [모드별 기능과 옵션](#모드별-기능과-옵션)
6. [지원 확인된 다른 모드](#지원-확인된-다른-모드)
7. [패처 옵션](#패처-옵션)
8. [자주 묻는 질문](#자주-묻는-질문)
9. [저작권과 책임](#저작권과-책임)

## 준비물

| 항목 | 내용 |
|---|---|
| 게임 | Play 스토어 정품 **1.19.22** (다른 버전은 패처가 멈춥니다) |
| PC | Windows 10/11, 인터넷 (처음 한 번 도구를 받습니다, 약 200MB) |
| 휴대폰 | USB 케이블, **USB 디버깅** 켜기 |

> USB 디버깅: 설정 → 휴대전화 정보 → 소프트웨어 정보 → **빌드번호를 7번** 누르기 → 설정 → 개발자 옵션 → USB 디버깅 켜기

## 1. 패처로 게임 고치기 (처음 한 번)

> [!WARNING]
> 처음 패치할 때 정품 앱을 지우고 다시 설치하므로 **휴대폰 안의 세이브가 지워집니다.**
> 서명이 정품과 달라서 그 위에 덮어쓸 수 없기 때문입니다. 패처는 `세이브 삭제 동의`를 직접 입력해야만 지웁니다.
> 같은 PC로 다시 패치할 때는 세이브가 유지됩니다.

1. [Releases](../../releases/latest)에서 **`DS_Pocket_Patcher.zip`** 을 받아 압축을 풉니다.
2. 휴대폰을 USB로 연결하고 휴대폰에 뜨는 **USB 디버깅 허용**을 누릅니다.
3. **`Patch.cmd`** 를 더블클릭합니다.
4. 화면 안내를 따릅니다.

```
=== 돈 스타브 포켓 에디션 모드 패처 (1.19.22) ===
휴대폰에 설치된 정품 게임을 이 PC로 가져와 모드 기능을 넣고 다시 설치합니다.
게임 파일은 이 PC 밖으로 보내지 않습니다.

기기: R5XXXXXXXX
휴대폰에서 게임 APK를 가져오는 중...
아이템 겹치기 한도를 99개로 늘릴까요? (게임 밸런스가 바뀝니다) [Y/n]
패치하는 중... (1~3분)
이 PC 전용 서명 키를 만들었습니다 (keys 폴더). 다음 업데이트에도 같은 키가 필요하니 지우지 마세요.
...
끝났습니다. 게임에서: 옵션 > 모드 > 모드 가져오기 > 휴대폰에서 선택 > Download/DSMods_Mobile/DS_Mobile_Mods.zip
```

패처가 하는 일:
- 휴대폰의 정품 APK를 받아 버전(해시)을 확인하고, `original-apks` 폴더에 사본을 둡니다.
- 모드 메뉴와 모드 가져오기 기능을 넣습니다. 원하면 아이템 겹치기를 99개로 바꿉니다.
- 이 PC에서 만든 키로 서명해 설치하고, 모드 묶음 ZIP을 휴대폰 `Download/DSMods_Mobile` 에 넣습니다.
- 라이선스(정품) 확인은 건드리지 않습니다.

패치가 끝나면 게임의 **옵션** 메뉴에 **모드** 버튼이 생깁니다.

![옵션 메뉴에 생긴 모드 버튼](docs/images/options-menu.jpg)

## 2. 모드 받아서 넣기

PC 없이 휴대폰만으로 할 수 있습니다.

1. 휴대폰 브라우저로 [Releases](../../releases/latest)를 열고 원하는 모드 ZIP을 받습니다.
   - 하나씩: `mobile_maptravel.zip` 처럼 모드별 파일
   - 한 번에: `DS_Pocket_Mods_All.zip` (모드 10개 전부)
2. 게임 → **옵션 → 모드 → 모드 가져오기 → 휴대폰에서 선택** → 받은 ZIP을 고릅니다.
3. **가져오기**를 누르면 게임이 다시 시작됩니다.
4. **옵션 → 모드**에서 모드를 고르고 **활성화 → 저장 및 재시작**.

| 모드 가져오기 | 모드 관리 |
|---|---|
| ![모드 가져오기 화면](docs/images/mod-import.jpg) | ![모드 관리 화면](docs/images/mod-manager.jpg) |

- 같은 이름의 모드를 다시 가져오면 새 버전으로 바뀌고, 다른 모드는 그대로 남습니다.
- 모드를 빼려면 모드 관리에서 고른 뒤 **삭제**합니다.
- 옵션이 있는 모드는 **모드 설정**에서 바꿉니다.

| 모드 설정 | 켜진 모드 안내 (게임 시작 시) |
|---|---|
| ![모드 설정 화면](docs/images/mod-settings.jpg) | ![켜진 모드 목록](docs/images/mods-loaded.jpg) |

## 모드 목록

| 모드 | 하는 일 | 받기 |
|---|---|---|
| [Map Travel](#map-travel) | 지도에서 길게 누른 곳까지 자동으로 걸어감 | [ZIP](../../releases/latest/download/mobile_maptravel.zip) |
| [Craft Helper](#craft-helper) | 제작 5개/최대 연속, 자주 쓰는 레시피 고정 | [ZIP](../../releases/latest/download/mobile_crafthelper.zip) |
| [Geometric Place](#geometric-place) | 심기·건설 위치를 격자에 맞춤 | [ZIP](../../releases/latest/download/mobile_geoplace.zip) |
| [Show Me Pocket](#show-me-pocket) | 나무·덤불·작물의 성장·수확 정보 표시 | [ZIP](../../releases/latest/download/mobile_showme.zip) |
| [Health Bar](#health-bar) | 싸우는 상대의 체력 막대와 숫자 | [ZIP](../../releases/latest/download/mobile_healthbar.zip) |
| [Inventory Drop](#inventory-drop) | 1개/전부 버리기, 줄지어 놓기 | [ZIP](../../releases/latest/download/mobile_invdrop.zip) |
| [Quick Swap](#quick-swap) | 버튼 하나로 장비 교체·음식 먹기 | [ZIP](../../releases/latest/download/mobile_quickswap.zip) |
| [Quick Everything](#quick-everything) | 달리기·채집·제작 등 속도 조절 | [ZIP](../../releases/latest/download/mobile_quickeverything.zip) |
| [Pause Position](#pause-position) | 일시정지 버튼을 시계 옆으로 | [ZIP](../../releases/latest/download/mobile_pauseposition.zip) |
| [Pocket Fixes](#pocket-fixes) | 상자 간격, 비팔로 잔가지, 지금 저장 버튼 | [ZIP](../../releases/latest/download/mobile_pocketfixes.zip) |
| **전부** | 위 10개를 한 파일로 | [ZIP](../../releases/latest/download/DS_Pocket_Mods_All.zip) |

게임에 기본으로 들어가는 **Damage Indicators**(s1m13, MIT)도 모드 관리에서 켤 수 있습니다.

## 모드별 기능과 옵션

### Map Travel
지도에서 원하는 곳을 **1초쯤 누르고 떼면** 지도가 닫히고 캐릭터가 그곳까지 걸어갑니다.
호수와 바다는 육지를 따라 돌아가고, 바위·나무 같은 장애물을 피합니다.
맞거나, 빛 없이 어두워지거나, 길이 막히거나, 조이스틱을 움직이면 멈춥니다. 누른 채 끌면 취소되어 지도를 움직이다 출발하는 일은 없습니다.

옵션 없음. (위 맨 처음 GIF)

### Craft Helper
레시피 창에 **5개 / 최대** 버튼이 생겨 재료가 떨어질 때까지 이어서 만듭니다(조이스틱을 움직이면 멈춤).
**고정** 버튼을 누르면 왼쪽 위 막대에 레시피가 붙어, 제작 탭을 열지 않고 바로 만들거나 설치할 수 있습니다(최대 6개, 게임을 껐다 켜도 유지).

| 연속 제작 | 레시피 창 |
|---|---|
| ![5개 연속 제작](docs/images/crafthelper.gif) | ![5개·최대·고정 버튼](docs/images/crafthelper.jpg) |

| 옵션 | 값 (기본 굵게) |
|---|---|
| 반복 버튼 개수 | 3 / **5** / 10 |
| 고정 레시피 막대 | **켜기** / 끄기 |

### Geometric Place
심기나 건설 미리보기가 고른 격자에 맞춰지고, 주변 점이 **초록(놓을 수 있음) / 빨강(안 됨)** 으로 다음 자리를 알려 줍니다.
묘목·베리 덤불·솔방울·건물을 줄 맞춰 놓기 좋습니다. 벽과 바닥 타일은 게임 원래 격자를 씁니다.

![격자 점 표시](docs/images/geoplace.jpg)

| 옵션 | 값 (기본 굵게) |
|---|---|
| 격자 간격 | **자동 (필요 간격)** / 0.5 / 1 / 2 / 끄기 |
| 격자 점 표시 | **켜기** / 끄기 |
| 점 범위 | 좁게 (5x5) / **기본 (7x7)** / 넓게 (9x9) |

### Show Me Pocket
나무·덤불·풀·작물·건조대·냄비·벌통 가까이 가면 이름 아래에 **성장 단계, 다시 자라는 시간, 남은 수확 횟수, 조리·건조 시간**이 나옵니다.
인벤토리 설명에도 남은 사용 횟수, 방어력 같은 수치가 붙습니다.

![베리 덤불 준비됨, 남은 수확 5회](docs/images/showme.jpg)

| 옵션 | 값 (기본 굵게) |
|---|---|
| 주변 물체 정보 | **켜기** / 끄기 |

### Health Bar
나와 싸우는 일반 생물 머리 위에 **체력 막대와 숫자**가 뜹니다(보스 제외).
받은 피해와 회복이 숫자로 떠오르며, Damage Indicators를 켜 두면 겹치지 않게 숫자는 꺼집니다.

![거미 체력 100/100](docs/images/healthbar.jpg)

옵션 없음.

### Inventory Drop
인벤토리 아이템을 누르면 나오는 메뉴 옆에 **1개 버리기 / 전부 버리기 / 줄지어 놓기**(앞에 한 줄씩, 최대 40개)가 붙습니다.

![1개 버리기, 전부 버리기, 줄지어 놓기](docs/images/invdrop.jpg)

옵션 없음.

### Quick Swap
행동 버튼 옆의 동그란 버튼입니다.
- **탭**: 고른 칸(손·몸·머리 등)의 다음 장비로 바꾸거나, 음식 칸이면 가장 빨리 상할 음식을 먹습니다(체력·정신력이 깎이는 음식은 제외).
- **길게 누르고 끌기**: 손 / 몸 / 머리 / 등 / 목 / 음식 중 칸을 고릅니다.
- 바꾸다 아이템이 땅에 떨어지게 되면 바꾸지 않습니다.

![칸 고르기 원형 메뉴](docs/images/quickswap.jpg)

| 옵션 | 값 (기본 굵게) |
|---|---|
| 언어 | **한국어** / English |
| 좌우 위치 | -120 / -60 / **0** / +60 |
| 상하 위치 | -60 / **0** / +60 / +120 |
| 크기 | 80% / **100%** / 120% |

### Quick Everything
동작별 속도를 따로 정합니다. 모두 기본 1배(꺼짐)이고, 냄비 조리 시간은 바꾸지 않습니다.

![속도 설정 화면](docs/images/mod-settings.jpg)

| 옵션 | 값 (기본 굵게) |
|---|---|
| 달리기, 바닥 아이템 줍기, 식물 채집, 벌목, 채광, 삽질, 망치질, 제작, 요리 시작 동작 | 0.5x / **1x** / 1.25x / 1.5x / 2x / 3x |

### Pause Position
포켓 에디션 원래 일시정지 버튼을 **낮/밤 시계나 날씨 표시 옆**으로 옮깁니다. 모양·크기·동작은 원래 그대로입니다.
(위 게임 화면들의 시계 왼쪽 ⏸ 버튼)

| 옵션 | 값 (기본 굵게) |
|---|---|
| 붙일 위치 | **낮/밤 시계 왼쪽** / 날씨·온도 왼쪽 |
| 좌우 조정 | 왼쪽 80 / 왼쪽 40 / **기본** / 오른쪽 40 / 오른쪽 80 |
| 상하 조정 | 아래 80 / 아래 40 / **기본** / 위 40 / 위 80 |

### Pocket Fixes
1.19.22의 작은 불편을 고칩니다. 하나씩 끌 수 있습니다.
- 상자·아이스박스를 레시피 간격대로 촘촘히 놓기
- RoG 월드에서 비팔로에게 잔가지 먹이기
- 일시정지 메뉴에 **지금 저장** 버튼 (원하면 일시정지할 때 자동 저장)

![일시정지 메뉴의 지금 저장](docs/images/pocketfixes.jpg)

| 옵션 | 값 (기본 굵게) |
|---|---|
| 언어 | **한국어** / English |
| 상자 간격 | **촘촘히** / 게임 기본 |
| 비팔로 잔가지 | **켜기** / 끄기 |
| 지금 저장 버튼 | **켜기** / 끄기 |
| 일시정지할 때 저장 | **끄기** / 켜기 |

## 지원 확인된 다른 모드

아래 PC용 모드는 포켓 에디션으로 옮겨 이 모드 로더에서 동작을 확인했습니다.
원작자 허락을 받기 전이라 **이 저장소에서는 배포하지 않습니다.** 허락을 받으면 추가합니다.

| 원본 모드 | 원작자 | 원본 |
|---|---|---|
| ActionQueue Reborn | ActionQueue 제작자들 | [Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=1930794331) |
| Combined Status | rezecib 외 | [Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=574636989) |
| Display Food Values | Chikowitz (alks, gregdwilson 원작) | [Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=347079953) |
| Craft Pot | IvanX / IMalyugin | [Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=662872357) |
| Minimap HUD | squeek | [Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=188251898) |
| Wormhole Marks | \_Q\_ | [Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=323996352) |
| Extra Equip Slots | zzzzzzzs | [Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=2891889557) |
| Extended Map Icons | michi / IceGrog | [Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=1152443900) |

## 패처 옵션

`Patch.cmd` 를 그냥 실행하면 됩니다. 명령줄에서는 `patcher.ps1` 에 옵션을 줄 수 있습니다.

| 옵션 | 뜻 |
|---|---|
| `-Serial <기기>` | 기기가 여러 대 연결됐을 때 고르기 (`adb devices` 의 이름) |
| `-NoStack99` | 아이템 겹치기 99개 변경을 넣지 않기 |
| `-ApkFolder <폴더>` | 휴대폰 대신 폴더의 APK를 패치만 하고 설치하지 않기 |

처음 실행할 때 받는 도구는 모두 공식 주소에서 받고 SHA-256을 확인합니다(`patcher/tools.json`):
Node.js, Eclipse Temurin Java 21, Android build-tools·platform-tools, smali/baksmali 2.5.2(Maven Central).

## 자주 묻는 질문

**세이브를 옮길 수 있나요?**
처음 패치할 때 정품 앱을 지워야 해서 휴대폰 안 세이브는 사라집니다. 그 뒤로는 같은 PC로 패치하면 유지됩니다.

**정품으로 되돌리려면?**
패치된 앱을 지우고 Play 스토어에서 다시 설치하면 됩니다.

**Play 스토어 업데이트는?**
자동 업데이트를 꺼 두세요. 게임이 업데이트되면 패처가 버전이 다르다며 멈춥니다.

**PC를 바꾸면?**
이전 PC의 `keys` 폴더를 그대로 옮기면 세이브를 지우지 않고 업데이트할 수 있습니다. 없으면 다시 지우고 설치해야 합니다.

**모드가 안 보여요.**
옵션 → 모드에서 **활성화**한 뒤 **저장 및 재시작**을 눌렀는지 확인하세요.

## 저작권과 책임

- Don't Starve: Pocket Edition은 Klei Entertainment의 저작물입니다. 이 저장소에는 게임 파일이 없으며, 패처는 사용자가 가진 정품을 사용자 PC에서만 고칩니다.
- 이 저장소의 모드와 패처는 직접 만든 것이며 [MIT 라이선스](LICENSE)로 공개합니다. 출처는 [CREDITS.md](CREDITS.md)에 있습니다.
- 비공식 도구이며 사용 책임은 사용자에게 있습니다. 모드 사용 중 문제는 Klei가 도와줄 수 없습니다.

## 관리 (개발자용)

```
mods/<모드>/        모드 소스 (modinfo.lua, modmain.lua …)
patcher/            PC 패처 (patcher.ps1, engine/, tools.json)
patcher/android-helper/  패처가 넣는 모드 가져오기 화면(Java) 소스
scripts/build-release.cjs  Releases 파일 만들기
docs/images/        README 화면
```

Releases 파일 만들기: `node scripts/build-release.cjs` → `dist/` 에 패처 ZIP, 모드별 ZIP, 전체 ZIP, `SHA256SUMS.txt`.
