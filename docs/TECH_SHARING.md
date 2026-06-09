# glab-release-flow

## 1. 개요

### 1.1 배경 및 목적

파일럿 오픈 단계의 개발 환경에서 **정식 오픈 단계**로 전환되면서, Git 브랜치 전략도 운영 환경과 동일한 엄격한 기준으로 변경되었습니다. 이에 따라 릴리즈 절차를 수립하였으나, **일 2~3회 이상 반복되는 수작업**이 발생하였습니다.

특히 **AA 1명이 6개 레포지토리를 동시에 관리**하는 운영 구조에서는, 동일한 브랜치 생성, Release/Tag 생성, MR 생성 작업을 저장소별로 반복해야 했습니다. 이 반복 작업은 단순히 시간이 많이 드는 수준을 넘어, 누락, 순서 오류, 커뮤니케이션 지연 같은 운영 리스크로 이어질 수 있었습니다.

이 프로젝트는 다음과 같은 목표로 구성되었습니다.

- **배포 단계 명확화·안정화**: Release Flow를 3단계로 표준화하고 스크립트로 일괄 실행
- **수작업 비효율 제거**: 브랜치 생성, Release Note/Tag 생성, MR 생성을 자동화
- **다중 레포지토리 반복 작업 축소**: 동일 작업을 6개 저장소에 반복 적용하는 부담 완화
- **배포 담당자 생산성 향상**: 반복 작업 최소화 및 오류 감소

### 1.2 핵심 가치

| 항목 | 내용 |
|------|------|
| **일관성** | 모든 프로젝트에 동일한 릴리즈 절차 적용 |
| **반복 작업 절감** | AA 1인이 6개 레포지토리에 수행하던 동일 작업을 표준화·자동화 |
| **추적성** | Git 태그·Release Note·MR 이력으로 배포 내역 추적 |
| **알림 연동** | Teams 웹훅으로 작업 완료 시점 실시간 공유 |

---

## 2. 구성 요소

### 2.1 전체 구성 요소 개요

```
┌─────────────────────────────────────────────────────────────────────┐
│                     glab-release-flow 구성 요소                        │
├─────────────────────────────────────────────────────────────────────┤
│  [bin/]        오케스트레이션 스크립트 (다중 프로젝트 선택·실행·요약)       │
│  [glab-action/]  단일 프로젝트용 Git/GitLab(glab) 실제 동작 로직          │
│  [bin/webhook/]  Teams Adaptive Card 알림 전송 공통 모듈                 │
│  [config/]     설정 (variables.yml, teams_card_template.json)          │
└─────────────────────────────────────────────────────────────────────┘
```

### 2.2 각 구성 요소 설명

| 구성 요소 | 경로 | 역할 |
|-----------|------|------|
| **run 스크립트** | `bin/pre-release/`, `bin/release/`, `bin/post-release/` | 프로젝트 선택, `variables.yml` 읽기, glab-action 호출, 요약 수집 후 Teams 알림 |
| **glab-action** | `glab-action/pre-release/`, `release/`, `post-release/` | 단일 저장소 기준 Git·glab CLI 실행 (브랜치 생성, Release/Tag, MR 생성) |
| **send-teams** | `bin/webhook/send-teams.sh` | `RESULT_LINES_FILE`/`RESULT_LINES`를 읽어 템플릿 치환 후 curl로 웹훅 전송 |
| **variables.yml** | `config/variables.yml` | `base_dir`, `project_dir`, `base_projects`, `teams_webhook_url`, `teams_template_file` |
| **teams_card_template.json** | `config/teams_card_template.json` | Adaptive Card JSON, `__LINES__` 플레이스홀더에 요약 치환 |

---

## 3. 프로젝트 설계 구조

### 3.1 디렉터리 구조

```
glab-release-flow/
├── bin/                          # 오케스트레이션 레이어
│   ├── pre-release/
│   │   └── run-create-release-branch.sh   # 다중 프로젝트 브랜치 생성
│   ├── release/
│   │   └── run-create-release-and-tag.sh  # 다중 프로젝트 Release·Tag
│   ├── post-release/
│   │   └── run-merge-release-to-main.sh  # 다중 프로젝트 MR 생성
│   └── webhook/
│       └── send-teams.sh                  # Teams 알림 공통 모듈
│
├── glab-action/                  # 실행 레이어 (단일 저장소)
│   ├── pre-release/
│   │   └── create-release-branch.sh       # Git fetch/checkout/push
│   ├── release/
│   │   └── create-release-and-tag.sh      # glab release, 태그, MR 내역 수집
│   └── post-release/
│       └── merge-release-to-main.sh      # glab mr create
│
├── config/
│   ├── variables.yml             # 프로젝트 목록·경로·Teams 웹훅 URL
│   └── teams_card_template.json  # Adaptive Card 템플릿
│
├── docs/
│   └── TECH_SHARING.md           # 기술 공유 자료 (본 문서)
└── README.md
```

### 3.2 실행 흐름

```
[사용자]
   │
   ▼
bin/pre-release/run-create-release-branch.sh
   │  · variables.yml 로드 (base_projects, project_dir)
   │  · 프로젝트 선택 (대화형 또는 --projects "1 2 3")
   │  · 각 프로젝트 디렉터리에서 glab-action 호출
   │  · summary_block > SUM_TMP (파이프 없이, 배열 유지)
   │  · RESULT_LINES JSON 배열 빌드 → LINES_FILE
   │  · bin/webhook/send-teams.sh (RESULT_LINES_FILE 전달)
   ▼
glab-action/pre-release/create-release-branch.sh
   │  · git fetch / checkout / pull
   │  · git checkout -b <branch> / git push origin <branch>
   ▼
[GitLab 원격 저장소]
```

### 3.3 Release Flow 3단계

| 단계 | 실행 스크립트 | glab-action | 산출물 |
|------|---------------|-------------|--------|
| **pre-release** | `run-create-release-branch.sh` | `create-release-branch.sh` | `release/YYYYMMDDn` 브랜치 생성·push |
| **release** | `run-create-release-and-tag.sh` | `create-release-and-tag.sh` | Git 태그, Release Note(MR·커밋 목록), `glab release create` |
| **post-release** | `run-merge-release-to-main.sh` | `merge-release-to-main.sh` | `release/** → main` MR 생성 |

---

## 4. 사용 기술

### 4.1 핵심 기술 스택

| 분류 | 기술 | 용도 |
|------|------|------|
| **스크립트** | Bash | 오케스트레이션, YAML 파싱(awk), 파일·배열 처리 |
| **Git** | git CLI | fetch, checkout, pull, push, tag, log |
| **GitLab** | glab (GitLab CLI) | `glab release create`, `glab mr create`, `glab mr list/view` |
| **알림** | curl + Microsoft Adaptive Cards | Teams 웹훅(Power Automate) POST |
| **설정** | YAML | variables.yml (프로젝트 목록, 경로, 웹훅 URL) |

### 4.2 기술적 특징

- **다중 프로젝트 일괄 처리**: `base_projects` 배열 기준으로 선택·순차 실행
- **배열 안정성**: 요약 함수를 파이프라인 없이 `> 파일`로 실행해 서브쉘에서 배열 소실 방지
- **Teams 카드**: 한 줄당 TextBlock으로 구성해 줄바꿈·리스트 표시 보장
- **환경변수 지원**: `TEAMS_DRY_RUN=1`, `TEAMS_WEBHOOK_URL` 오버라이드

---

## 5. 설정 가이드

### 5.1 사전 요구사항

- **glab CLI** 설치 ([GitLab CLI](https://gitlab.com/gitlab-org/cli/-/releases))
- **Git** 설치 및 `chmod +x bin/*/*.sh bin/webhook/*.sh`
- **GLAB_TOKEN** 환경변수 (GitLab Personal Access Token)

### 5.2 variables.yml 설정 예시

```yaml
base_dir: "/path/to/glab-release-flow"
project_dir: "/path/to/your-projects"
teams_webhook_url: "https://....powerplatform.com/.../invoke?..."
teams_template_file: "teams_card_template.json"
base_projects:
  - "us-fims-front"
  - "us-fims-api-service"
  # ...
```

### 5.3 비대화형 실행 예시

```bash
# pre-release
./bin/pre-release/run-create-release-branch.sh --branch release/202602131 --projects "1 2 3"

# release (대화형 입력 필요)
./bin/release/run-create-release-and-tag.sh

# post-release (대화형 입력 필요)
./bin/post-release/run-merge-release-to-main.sh
```

### 5.4 Teams 알림 테스트 (DRY RUN)

```bash
TEAMS_DRY_RUN=1 ./bin/pre-release/run-create-release-branch.sh --branch test/45678 --projects "1"
```

---

## 6. 요약 및 공유 포인트

- **배경**: 파일럿→오픈 전환으로 브랜치 전략·릴리즈 절차가 엄격해짐
- **목적**: 2~3회/일 반복 수작업 자동화, 배포 단계 명확화, 담당자 생산성 향상
- **구성**: bin(오케스트레이션) → glab-action(Git/glab) → webhook(Teams 알림)
- **기술**: Bash, Git, glab CLI, YAML, curl, Adaptive Cards
- **설정**: variables.yml로 프로젝트·경로·웹훅 통합 관리

---

*glab-release-flow 기술 공유 자료 v1.0*
