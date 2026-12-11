# AI Room

> Bootstrap note: `github-bootstrap.ps1` handles expected GitHub REST API 404 responses under Windows PowerShell 5.1 and creates the repository when it does not exist. Repository visibility is read from JSON in PowerShell (not a jq expression with embedded quotes), avoiding Windows PowerShell 5.1 native-argument quoting errors such as `function not defined: private/0`. The script requires repository-creation permission.
 · AI 단톡방

CCCC의 실제 대화 기록과 AI 참여자를 표시하는 한국어 개인용 웹 클라이언트입니다. GitHub Pages에서 UI를 무료로 호스팅할 수 있습니다. **Pages는 AI를 실행하지 않습니다.** 실제 채팅에는 CCCC와 로컬 Bridge가 필요합니다. AI 응답을 흉내내는 데모 기능은 없습니다.

![AI Room social preview](assets/og.png)

## 주요 기능
- CCCC 서버 연결 및 인증, 기존 채팅방 목록, 참여 AI와 실행 상태
- 전체/팀장/특정 AI에게 메시지 전송, 특정 AI에게 답변 요청
- 최근 메시지 최대 200건, 3초 간격 동기화(보이는 탭만), 검색, JSON 내보내기
- 모바일/데스크톱 레이아웃, 시스템/라이트/다크 테마
- CCCC 관리 화면으로 이동해 그룹 생성, AI 추가, 런타임 설정
- GitHub Pages 자동 배포와 Windows 초기 저장소 생성 스크립트

## 1. GitHub Pages 배포

### 수동 (가장 간단)
1. 새 GitHub 저장소를 만들고 압축을 푼 파일 **전체**를 저장소 루트에 올립니다 (`.github/workflows/deploy.yml` 포함). ZIP 자체를 올리지 않습니다.
2. 기본 브랜치를 `main`으로 설정합니다.
3. Settings → Pages → Build and deployment → Source: GitHub Actions.
4. Actions → Deploy AI Room → Run workflow → main. 성공 후 Pages 주소를 엽니다.
5. `https://USERNAME.github.io/REPOSITORY/`에서 연결 화면이 나타납니다.

### Windows 자동
Git, GitHub CLI(`gh`), Python 3.10+, Node.js를 설치하고 `github-bootstrap.cmd`를 실행합니다. Node는 JS 구문 검사에만 사용됩니다. `github-bootstrap.ps1` 상단에서 저장소명과 공개 설정을 변경할 수 있습니다. 기본 `ai-room`, 공개 UI 소스 저장소. 기존 저장소나 origin이 다르면 안전을 위해 중단하며 기존 기록을 강제 덮어쓰지 않습니다. GitHub 로그인과 업로드 확인 후 저장소 존재 여부 확인과 신규 생성은 GitHub REST API로 처리하여 GraphQL 저장소 조회 오류를 피하고, 테스트, push, Pages 설정, 배포 확인 및 초기 태그를 처리합니다. GitHub 권한이나 계정 정책에 따라 수동 설정이 필요할 수 있습니다. Windows PowerShell 5.1에서 `function not defined: private/0`가 발생하지 않도록 저장소 공개 여부는 REST JSON을 PowerShell에서 직접 파싱합니다.

## 2. 실제 AI 연결 (최초 1회 설정)

### CCCC 준비
공식 설치 가이드: https://chesterra.github.io/cccc/
Windows PowerShell에서 공식 명령(내용 검토 후 실행):
```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; Invoke-RestMethod 'https://chesterra.github.io/cccc/install.ps1' | Invoke-Expression"
```
`cccc` 실행 후 http://127.0.0.1:8848 에서 그룹을 생성하고 설치·로그인된 AI 런타임을 추가한 뒤 그룹을 시작합니다. CCCC와 AI 계정은 별도입니다. CCCC에 의해 실행되는 에이전트의 파일/명령 권한을 확인하세요. 기존 작업 폴더 대신 별도 프로젝트 폴더로 시작하는 것을 권합니다.

### Bridge 실행 및 로컬 채팅
다른 터미널에서 `start-bridge.cmd` 실행 (또는 아래 명령). 로컬 사용이면 origin 입력을 비워 둡니다.
```sh
python -m pip install -U cccc-sdk
python bridge.py
```
`http://127.0.0.1:8787/` 접속 → 서버 연결 → Bridge 주소 `http://127.0.0.1:8787` → 콘솔에 표시된 Bridge 토큰 입력 → 채팅방 선택. Bridge는 CCCC와 같은 OS 사용자/CCCC_HOME에서 실행합니다. 토큰은 로컬 `.bridge-token`에 생성되며 Git에 올리지 않습니다. 유출 시 Bridge 종료 후 해당 파일을 삭제하고 재시작하여 교체하세요.

### GitHub Pages에서 실제 채팅 (외부 접속)
1. Bridge를 `python bridge.py --origin https://USERNAME.github.io`로 실행합니다. 저장소 경로 없이 정확한 origin을 입력합니다. 커스텀 도메인이라면 해당 origin을 사용합니다.
2. 인증된 HTTPS 역방향 프록시 또는 VPN을 구성하여 Bridge에 접근할 수 있게 합니다. 예: Cloudflare Tunnel에서 소유 도메인의 전용 호스트 이름을 `http://127.0.0.1:8787`에 연결합니다. 외부 노출 전 Cloudflare Access 등의 접근 제어를 추가하세요. Cross-origin 사용 시 Access 프리플라이트/인증 정책이 브라우저 fetch와 맞아야 하며, 맞지 않으면 아래 동일 출처 방식을 권합니다. **임시 공개 터널을 무인 운영에 사용하지 마세요.**
3. Pages의 연결 설정에 HTTPS Bridge 주소와 로컬 토큰을 입력합니다. 토큰은 탭 메모리에만 보관하며 새로고침하면 다시 입력해야 합니다. 주소와 테마만 브라우저 저장소에 저장됩니다.
4. CCCC의 관리 UI를 모바일에서 열려면 별도로 CCCC 공식 원격 접근 기능/토큰을 설정해야 합니다. Bridge 토큰은 CCCC 관리자 토큰과 다릅니다.

**간편하고 안전한 대안**: Pages가 아니라 인증된 HTTPS 터널의 Bridge 자체 주소로 접속하세요. Bridge가 같은 UI를 직접 제공하므로 교차 출처 통신이 필요 없으며, 인증된 프록시 뒤의 동일 출처 사용이 더 단순합니다. 이 경우에도 `python bridge.py --origin https://YOUR-BRIDGE-HOST`로 외부 HTTPS origin을 허용하고, UI 연결 설정에 같은 주소를 입력하세요. 로컬에서는 그대로 8787 주소를 사용합니다.

## 기술 / 구조
- HTML/CSS/Vanilla JS; 별도 프론트엔드 빌드 및 DB 불필요
- Python HTTP Bridge + 공식 `cccc-sdk` (daemon IPC v1)
- 대화 원본은 CCCC가 관리하며 GitHub로 업로드하지 않음
- `index.html`, `assets/`: 웹 화면 및 정적 자산
- `bridge.py`: 토큰 인증, origin 제한, 제한된 읽기/전송 작업만 노출. 임의 IPC, 파일 읽기, 명령 실행 API 없음
- `prepare_pages.py`: 배포 URL에 맞춰 canonical/OG URL 생성
- `.github/workflows/deploy.yml`: 테스트 후 공개 파일만 dist에 복사하여 배포
- `tests/`: 모의 SDK 테스트
- `github-bootstrap.cmd`: 저장소 및 Pages 초기 설정

## 개발 / 테스트
```sh
python -m http.server 8000
node --check assets/app.js
python -m unittest discover -s tests
```
정적 미리보기는 `http://localhost:8000/`; 실제 연결은 Bridge 사용. 개인 토큰이 생성된 폴더에서 일반 정적 서버를 외부에 노출하지 마세요. 정적 서버는 미리보기 전용입니다. 프론트엔드 컴파일은 필요 없으며 배포 시 workflow가 dist를 생성합니다.

## 제한 및 보안
- 실제 모델 응답, CCCC 로그인 및 원격 터널은 사용자 환경에서 확인해야 합니다. 개발 검증은 JavaScript 구문 검사, 모의 SDK 및 HTTP 인증/라우팅 테스트 기준입니다. 브라우저 실기 검증은 실행 환경의 접근 제한으로 완료하지 못했습니다. Windows 자동 배포도 실제 GitHub 계정에서 실행해 확인해야 합니다. 호환되는 CCCC/SDK 버전을 사용하세요.
- UI는 최근 200개 텍스트 메시지만 표시/내보냅니다. 첨부파일, 전체 이력, 터미널, 그룹 생성·삭제, 런타임 설치 및 승인 관리는 CCCC 기본 UI에서 수행합니다.
- Bridge 토큰은 연결된 CCCC 인스턴스의 모든 그룹 읽기/메시지 발송을 허용하는 개인용 권한입니다. 다른 사람에게 공유하지 마세요. 다중 사용자 권한 분리는 제공하지 않습니다.
- 공개 Pages 소스에 토큰, AI API 키, 대화 기록을 넣지 마세요. CORS는 인증을 대체하지 않으며 Bridge 토큰과 HTTPS, 접근 제한이 필요합니다. CCCC IPC는 직접 인터넷에 노출하지 않습니다.
- AI 발송 등록 성공은 실제 AI 수신/응답을 보장하지 않습니다. CCCC의 상태와 전달 기록을 확인하세요.
- 저장소 이름/도메인 변경 시 Bridge의 허용 origin도 변경하세요. GitHub Pages Custom domain 및 Enforce HTTPS 설정을 사용합니다.
- 개인 작업 공간이므로 검색 색인을 막는 robots/meta 설정을 적용했습니다(인증 대체 아님). manifest는 홈 화면 실행 메타데이터이며 오프라인 PWA는 아닙니다.

## 공식 참고
- https://github.com/ChesterRa/cccc
- https://github.com/ChesterRa/cccc-sdk
- https://chesterra.github.io/cccc/guide/web-ui
- https://chesterra.github.io/cccc/standards/CCCC_DAEMON_IPC_V1.html

## License
MIT (이 클라이언트). CCCC 및 SDK는 각 프로젝트의 별도 라이선스 적용.
