<p align="center"><img src="docs/icon.png" width="128" alt=""></p>

# DisplayBar

맥 메뉴바에서 디스플레이의 해상도, 주사율, 밝기, 회전, 배치를 조절합니다. 패널의
실제 픽셀과 비율이 맞는 해상도만 보여주므로 화면이 찌그러지지 않습니다.

[English](README.md)

<p align="center"><img src="docs/menubar.png" width="360" alt="DisplayBar 패널"></p>

## 기능

- **해상도**: 자주 쓸 만한 크기는 버튼으로, 전체는 슬라이더로 고릅니다.
- **주사율**: 버튼으로 고릅니다. 지금 해상도에서 안 되는 값은 흐리게 보입니다. 고른
  값은 해상도를 바꿔도 가능하면 유지됩니다.
- **★**: 가장 선명한 해상도와 가장 빠른 주사율에 붙습니다.
- **밝기**: 맥 화면과 DDC/CI에 응답하는 모니터는 백라이트를 조절합니다. 그 밖의
  모니터는 앱이 켜져 있는 동안 화면 색을 어둡게 합니다.
- **밝기 키**: 키보드 밝기 키로 포인터가 있는 외장 모니터를 조절합니다. Settings에서
  켭니다.
- **한/영 표시**: 한글 입력 중에는 메뉴바 아이콘의 화면이 채워져 맥의 입력 메뉴를
  대신합니다. Settings에서 켭니다.
- **회전**: 외장 모니터만 됩니다.
- **미러링**: 화면마다 어느 화면을 보여줄지 고릅니다. 나머지 화면은 그대로입니다.
- **배치**: 그림에서 모니터를 끌어 옮기고, 주 모니터를 바꿉니다.
  **Arrange…** 는 시스템 설정의 디스플레이 화면을 엽니다.
- **프리셋**: 맨 아래 책갈피로 모든 화면의 해상도, 주사율, 밝기를 이름 붙여 저장하고
  한 번에 적용합니다.
- **Undo**: 해상도, 주사율, 위치를 바꾸거나 프리셋을 적용한 뒤 15초 동안 보입니다.

## 설치

애플 실리콘 맥, macOS 14 Sonoma 이상이 필요합니다.

### 내려받기

1. [Releases](../../releases)에서 `DisplayBar-<버전>.zip`을 받아 `DisplayBar.app`을
   응용 프로그램 폴더로 옮깁니다.
2. 앱을 엽니다. 애플 공증을 받지 않아 처음에는 macOS가 막습니다. **완료**를 누르고
   **시스템 설정 › 개인정보 보호 및 보안**에서 **그래도 열기**를 누르세요.
3. 밝기 키를 쓰려면 Settings에서 켜고, 물어볼 때 **손쉬운 사용**에서 DisplayBar를
   허용하세요.

### 직접 빌드하기

Command Line Tools(`xcode-select --install`)나 Xcode가 필요하고, Swift 6 이상이어야
합니다.

```sh
git clone https://github.com/m0joonKim/DisplayBar.git
cd DisplayBar
scripts/build-app.sh
rm -rf /Applications/DisplayBar.app   # 예전 버전이 있으면
mv dist/DisplayBar.app /Applications/
open /Applications/DisplayBar.app
```

## 명령줄

`displayctl`은 앱 안의 `Contents/MacOS`에 있습니다. 디스플레이는 번호나 이름 일부로
지정합니다.

```sh
displayctl list
displayctl modes DELL
displayctl set DELL 1920x1080 60
displayctl brightness DELL 50
displayctl rotate DELL 90
displayctl main DELL
displayctl mirror LG DELL      # LG에 DELL 화면을 띄움. 끄려면 off
displayctl mirror on           # 모두 주 모니터를 따라감. 끄려면 off
```

## 동작 방식

해상도, 미러링, 위치는 macOS의 공개 기능(CoreGraphics)을 씁니다. 밝기와 회전은 공개된
방법이 없어 IOKit, DisplayServices, MonitorPanel의 비공개 기능을 씁니다. macOS
업데이트로 안 될 수 있습니다.

앱은 임시 서명이며 번들 식별자로만 구분됩니다. 업데이트해도 손쉬운 사용 권한이
유지되게 하기 위해서입니다. 같은 식별자를 쓰는 다른 앱은 DisplayBar로 취급됩니다.

## ZEUSLAP 모니터

3840×2400(16:10) ZEUSLAP은 자기 크기를 약 16:9인 53×30cm로 알려주어, macOS가 비율이
안 맞는 해상도를 보여줍니다. DisplayBar는 픽셀을 기준으로 합니다.

`Resources/Overrides`에는 이 모니터에 촘촘한 HiDPI 해상도를 주는 것으로 보이는 설정
파일이 있습니다. BetterDisplay가 만든 파일입니다. 쓰려면 아래를 실행하고
재시동하세요.

```sh
sudo mkdir -p /Library/Displays/Contents/Resources/Overrides
sudo cp -R Resources/Overrides/DisplayVendorID-4a8b /Library/Displays/Contents/Resources/Overrides/
```

## Claude Code로 만들었습니다

DisplayBar는 [Claude Code](https://claude.com/claude-code)로 작성했습니다.

## 라이선스

[MIT](LICENSE)
