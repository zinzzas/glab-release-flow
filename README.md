# glab-release-flow

GitLab(glab-cli) 기반의 Release Flow 자동화 스크립트입니다.
bin/ 디렉토리의 스크립트를 실행하면, 내부적으로 glab-action/의 실제 로직을 호출하여
release 브랜치 생성 → Release Note & Tag 생성 → main 병합까지의 흐름을 일관되게 처리합니다.

> 📄 **기술 공유 자료**: [docs/TECH_SHARING.md](docs/TECH_SHARING.md) — 개요, 구성요소, 설계 구조, 기술 스택, 설정 가이드
>
> 🤖 **OpenClaw 연계 계획**: [docs/OPENCLAW_INTEGRATION_PLAN.md](docs/OPENCLAW_INTEGRATION_PLAN.md) — 연계 아키텍처 초안, 시나리오, Phase 계획, 메신저 선정 기준

---

### 📁 Directory Structure
```
glab-release-flow/
├── bin/                    # 실행 스크립트 (오케스트레이션)
│   ├── pre-release/
│   │   └── run-create-release-branch.sh
│   ├── release/
│   │   └── run-create-release-and-tag.sh
│   ├── post-release/
│   │   └── run-merge-release-to-main.sh
│   └── webhook/
│       └── send-teams.sh   # Teams 알림 공통 모듈
│
├── glab-action/            # 실제 Git / GitLab(glab) 동작 로직
│   ├── pre-release/        # 릴리스 브랜치 생성
│   │   └── create-release-branch.sh
│   ├── release/            # 릴리스 생성 및 태그
│   │   └── create-release-and-tag.sh
│   └── post-release/       # 릴리스 브랜치를 메인 브랜치에 MR 생성
│       └── merge-release-to-main.sh
├── config/
│   ├── variables.yml       # 프로젝트 변수, Teams 웹훅 URL
│   └── teams_card_template.json
├── docs/
│   └── TECH_SHARING.md     # 기술 공유 자료
└── README.md
```
### 🔄 Release Flow 개요

Release Flow는 3단계 라이프사이클로 구성되고, 각 단계는 **/bin 디렉토리의 스크립트**를 통해 독립적으로 실행됩니다.
```
| 단계          | ▶️실행 방식                                     | 설명                   |
|--------------|-----------------------------------------------|-----------------------|
| pre-release  | bin/pre-release/run-create-release-branch.sh  | release/** 브랜치 생성   |
| release      | bin/release/run-create-release-and-tag.sh     | Release & Tag 생성     |
| post-release | bin/post-release/run-merge-release-to-main.sh | release/** → main 병합 |
```

### ▶️ 실행 흐름
```
User
 └─ bin/*/run-*.sh
     └─ glab-action/*/*.sh
         └─ git / glab CLI
```

### 🔧 설정 가이드
- 실행 전 glab cli 설치 ([gitlab-cli](https://gitlab.com/gitlab-org/cli/-/releases))
  - e.g.) glab_1.x.x_Windows_x86_64_installer.exe 등 운영 체제에 맞게 설치
- Git bash 설치 및 실행 권한 부여 ([git-for-windows/git](https://github.com/git-for-windows/git/releases/download/v2.52.0.windows.1/Git-2.52.0-64-bit.exe))
  - chmod +x bin/*/*.sh
- GitLab Personal Access Token 발급 및 환경변수 설정
  - GLAB_TOKEN: GitLab 개인 액세스 토큰
- git workspace는 clean 상태 권장
- config/variables.yml에서 프로젝트별 변수 설정 필요
  - base_dir: GitLab Release Flow 스크립트 경로
  - project_dir: Git workspace 프로젝트 최상위 경로
  - base_projects: 프로젝트 폴더명