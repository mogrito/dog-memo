# 강아지 메모

<img src="art/icon.png" width="160" alt="앉아 있는 포메라니안 그림">

화면 아래를 돌아다니는 포메라니안을 누르면 메모장이 열리는 앱입니다.

## 윈도우 설치

윈도우 10, 11에서 쓸 수 있고, 따로 설치할 프로그램은 없습니다.

1. [DogMemo.exe 내려받기](https://github.com/mogrito/dog-memo/releases/latest/download/DogMemo.exe)를 누릅니다.
2. 받은 파일을 계속 둘 폴더로 옮깁니다. 예: `문서` 폴더
3. `DogMemo.exe`를 더블클릭하면 화면 아래에 강아지가 나타납니다.
4. 메모 창 오른쪽 위 설정 아이콘에서 "윈도우 시작할 때 자동 실행"을 켜면, 컴퓨터를 켤 때마다 강아지가 나옵니다.

자동 실행을 켠 뒤 파일을 다른 폴더로 옮겼다면, 앱을 다시 켜서 자동 실행을 껐다 켜 주세요.

### 경고 창이 나올 때

정식 서명이 없는 개인 제작 앱이라 처음 켤 때 "Windows의 PC 보호" 창이 나올 수 있습니다. 이 페이지에서 받은 파일이 맞으면 "추가 정보"를 누르고 "실행"을 누릅니다.

받은 파일이 맞는지 확인하려면 PowerShell에서 아래 명령을 실행해, 나온 값을 [배포 페이지](https://github.com/mogrito/dog-memo/releases/latest)의 SHA256 값과 비교합니다.

```powershell
Get-FileHash .\DogMemo.exe
```

### 시계 옆에 아이콘 꺼내 두기

윈도우 11은 새 아이콘을 작업표시줄 시계 옆 `^` 안에 숨겨 둡니다. `^`를 누르고 강아지 얼굴을 작업표시줄로 끌어다 놓으면 항상 보입니다.

## 사용법

| 하고 싶은 일 | 방법 |
| --- | --- |
| 메모 열고 닫기 | 강아지나 시계 옆 아이콘 클릭 |
| 강아지 옮기기 | 강아지를 끌어서 놓기 |
| 메모 창 옮기기 | 메모 창 맨 위를 끌어서 놓기 |
| 새 메모 | "+ 새 메모" 또는 Ctrl+N |
| 메모 검색 | 검색 칸에 입력 또는 Ctrl+F |
| 목록으로 돌아가기 | Esc |
| 메모 창 닫기 | 오른쪽 위 X, 또는 목록에서 Esc |
| 표정, 크기, 가만히 있기, 자동 실행, 종료 | 설정 아이콘 또는 강아지 오른쪽 클릭 |

## 메모 저장 위치

메모는 쓰는 대로 자동 저장되고 인터넷으로 보내지 않습니다. 암호화하지 않으므로 비밀번호는 적지 마세요.

- 윈도우: `%APPDATA%\DogMemo\memos`에 메모마다 txt 파일로 저장
- 맥: `~/Library/Application Support/DogMemo/memos.json`

## 새 버전으로 바꾸기, 지우기

- 새 버전: 앱을 종료하고 새 `DogMemo.exe`를 기존 파일에 덮어씁니다. 메모는 그대로 남습니다.
- 지우기: 설정에서 자동 실행을 끄고 종료한 뒤 `DogMemo.exe`를 삭제합니다. 메모까지 지우려면 위 저장 폴더도 삭제합니다.

## 맥에서 쓰기

Apple Silicon 맥, macOS 14 이상에서 Xcode를 설치한 뒤 직접 빌드합니다. 단축키는 Ctrl 대신 Cmd를 씁니다.

```sh
git clone https://github.com/mogrito/dog-memo.git
cd dog-memo
mac/build.sh
open mac/build/DogMemo.app
```
