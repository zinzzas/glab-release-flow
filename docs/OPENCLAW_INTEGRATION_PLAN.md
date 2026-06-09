# OpenClaw Integration Plan

## 1. Goal

`glab-release-flow`는 현재 릴리즈 실행을 표준화한 CLI 엔진 역할을 하고 있다.  
OpenClaw를 연계하면 이 엔진 위에 다음 역할을 추가할 수 있다.

- 릴리즈 요청 해석
- 입력값 검증
- 단계별 실행 제어
- 실패 시 재시도 또는 중단 판단
- 결과 보고와 후속 액션 안내

즉, `glab-release-flow`는 실행 계층, OpenClaw는 운영 오케스트레이션 계층으로 분리하는 방향이 핵심이다.

---

## 2. Why OpenClaw

이 프로젝트는 이미 브랜치 생성, Release/Tag 생성, MR 생성, Teams 알림까지 자동화되어 있다.  
하지만 실제 운영에서는 여전히 다음과 같은 판단 작업이 남아 있다.

- 오늘 어떤 단계부터 실행해야 하는가
- 어떤 프로젝트 묶음을 대상으로 해야 하는가
- 브랜치명, 태그명, MR 제목이 규칙에 맞는가
- 실패 시 어느 프로젝트만 재실행해야 하는가
- 결과를 누구에게 어떤 채널로 공유할 것인가

특히 AA 1명이 여러 레포지토리를 동시에 관리하는 운영 구조에서는, 실행 자체보다도 "무엇을 언제 어떤 순서로 해야 하는지"를 매번 사람이 판단해야 하는 비용이 크다.  
OpenClaw는 이 판단과 가이드를 시스템화하는 데 적합하다.

---

## 3. Target Architecture

## 3.1 High-Level

```text
[User / Messenger]
        |
        v
[OpenClaw Conversation Layer]
        |
        +-- Release Orchestrator Agent
        +-- Validation Agent
        +-- Reporting Agent
        |
        v
[glab-release-flow CLI]
        |
        +-- bin/pre-release/run-create-release-branch.sh
        +-- bin/release/run-create-release-and-tag.sh
        +-- bin/post-release/run-merge-release-to-main.sh
        |
        v
[git / glab / Teams webhook]
```

## 3.2 Role Split

| Layer | Role |
|------|------|
| `glab-release-flow` | 실제 실행 담당. Git, glab, Teams 전송 수행 |
| OpenClaw | 사용자의 의도 해석, 단계 추천, 검증, 결과 요약 |
| Messenger | 사용자가 대화형으로 요청을 입력하고 결과를 수신하는 인터페이스 |

## 3.3 Recommended Principle

- OpenClaw는 가능하면 직접 Git 작업을 하지 않는다.
- 실제 실행은 기존 `glab-release-flow` 스크립트를 호출한다.
- OpenClaw는 입력 검증, 흐름 제어, 결과 해석에 집중한다.
- 향후에는 `--output json` 같은 기계 친화 출력이 추가되면 더 안정적으로 연계할 수 있다.

---

## 4. Integration Scenarios

## 4.1 Scenario A: Pre-release Assistant

가장 먼저 도입하기 좋은 시나리오다.

### User flow

1. 사용자가 메신저에서 "오늘 release 브랜치 생성 시작" 요청
2. OpenClaw가 다음 값을 질의
   - 브랜치명
   - 기준 브랜치
   - 대상 프로젝트 또는 프로젝트 그룹
3. Validation Agent가 규칙 점검
4. Release Orchestrator가 `run-create-release-branch.sh` 실행
5. 결과를 Teams + 메신저 요약으로 회신

### Expected value

- 수동 CLI 입력 실수 감소
- 프로젝트 선택 누락 감소
- 배포 시작 단계의 표준화

---

## 4.2 Scenario B: Release & Tag Assistant

### User flow

1. 사용자가 "오늘 release/tag 생성 진행" 요청
2. OpenClaw가 태그명, 브랜치명, 대상 프로젝트 확인
3. `run-create-release-and-tag.sh` 실행
4. 결과 요약 제공
   - 성공 프로젝트
   - 실패 프로젝트
   - 태그명
   - 릴리즈 노트 생성 여부

### Expected value

- 반복되는 릴리즈 생성 단계를 대화형으로 단순화
- 운영자가 릴리즈 상태를 한 화면에서 확인 가능

---

## 4.3 Scenario C: Post-release MR Assistant

### User flow

1. 사용자가 "release 브랜치를 main에 병합할 MR 생성" 요청
2. OpenClaw가 source/target 브랜치, 라벨, 제목, 설명 확인
3. `run-merge-release-to-main.sh` 실행
4. 결과 요약 제공
   - 성공 프로젝트 수
   - 실패 수
   - 프로젝트 목록

### Expected value

- 운영자가 MR 생성 규칙을 일관되게 유지 가능
- 프로젝트별 MR 상태 확인이 쉬움

---

## 4.4 Scenario D: Failure Recovery Assistant

중장기 시나리오다.

### User flow

1. 특정 단계 실패 발생
2. OpenClaw가 실패 로그를 분석
3. 실패 원인을 분류
   - 브랜치 중복
   - 인증 문제
   - 네트워크 문제
   - 권한 문제
4. 재실행 가능한 프로젝트만 선별
5. 재시도 명령을 제안 또는 자동 수행

### Expected value

- 운영자 개입 최소화
- 야간/긴급 배포 대응 강화

---

## 4.5 Scenario E: Release Reporting Assistant

### User flow

1. 릴리즈 완료 후 OpenClaw가 결과 수집
2. Markdown 리포트 생성
3. Teams/메신저/문서 저장소로 동시 공유

### Expected value

- 기술 공유 자료, 회고 자료, 운영 로그 축적
- 발표 자료 생성 자동화 기반 마련

---

## 5. Messenger Selection Plan

OpenClaw를 실제 운영에 붙일 때는 "어디서 대화할 것인가"를 먼저 정해야 한다.

## 5.1 Selection Criteria

| 기준 | 확인 포인트 |
|------|-------------|
| 접근성 | 배포 담당자와 협업자가 이미 사용하는 채널인가 |
| 인증/보안 | 사내 인증 체계와 충돌 없는가 |
| 메시지 구조화 | 버튼, 폼, 스레드, 멘션, 링크 제공이 쉬운가 |
| 실행 연계 | OpenClaw 또는 외부 워크플로와 연결하기 쉬운가 |
| 운영 로그 | 대화 이력과 실행 결과를 추적하기 쉬운가 |
| 확장성 | 향후 승인 플로우, 체크리스트, 재시도 기능으로 확장 가능한가 |

## 5.2 Candidate Comparison

| 후보 | 장점 | 주의점 |
|------|------|--------|
| Teams | 현재 알림 채널과 연결성 높음, 조직 사용 가능성 높음 | 대화형 봇/액션 확장 방식 검토 필요 |
| Slack | 봇/워크플로 연동이 풍부함 | 사내 표준 도구가 아니면 도입 장벽 존재 |
| 사내 메신저 | 사용자 접근성 높을 수 있음 | API/봇 연동 제약 가능성 큼 |
| Web Console / Internal Portal | 입력 폼 구조화 쉬움, 운영자 전용 UI 구성 가능 | 메신저 기반 즉시성은 낮아질 수 있음 |

## 5.3 Recommended First Choice

현재 Teams 웹훅 알림이 이미 들어가 있으므로, **1차 후보는 Teams**가 가장 현실적이다.

추천 이유:

- 이미 알림 경로가 존재함
- 운영자가 결과를 받는 채널과 입력 채널을 일치시키기 쉬움
- PoC 단계에서 "결과 확인" 경험을 빠르게 만들 수 있음

다만 아래 두 가지를 함께 검토하는 것이 좋다.

- Teams가 OpenClaw 대화 인터페이스로 충분한지
- 만약 대화형 입력 UX가 부족하면, 메신저는 Teams로 두고 입력 UI는 별도 웹 콘솔로 둘지

---

## 6. Phase Plan

## Phase 0. Preparation

목표: OpenClaw 연계를 위한 현재 구조 정리

### Tasks

1. 각 run 스크립트의 비대화형 옵션 정리
2. 출력 규격 표준화
3. 실패 코드 기준 정리
4. 메신저 후보와 보안 조건 파악

### Deliverable

- OpenClaw 연계 요구사항 문서
- 메신저 후보 비교표

---

## Phase 1. CLI-Friendly Hardening

목표: `glab-release-flow`를 에이전트가 호출하기 쉬운 구조로 정리

### Tasks

1. 모든 스크립트에 완전 비대화형 실행 가능 여부 점검
2. 요약 결과 JSON 출력 옵션 설계
3. 종료 코드 표준화
4. dry-run 일관성 강화

### Example target output

```json
{
  "step": "pre-release",
  "branch": "release/202603061",
  "success_projects": ["us-fims-front", "us-fims-api-service"],
  "failed_projects": []
}
```

### Deliverable

- OpenClaw가 호출 가능한 안정적 CLI 계약

---

## Phase 2. OpenClaw PoC

목표: pre-release 한 단계만 우선 연계

### Tasks

1. 사용자가 대화로 브랜치 생성 요청
2. OpenClaw가 브랜치명, base, 프로젝트 선택 유도
3. 입력 검증 후 `run-create-release-branch.sh` 호출
4. 결과 요약을 메신저와 Teams에 동시에 공유

### Success criteria

- 실제 브랜치 생성까지 대화형으로 완료
- 실패 시 사용자에게 원인과 재시도 선택지 제공

---

## Phase 3. End-to-End Flow

목표: pre-release, release, post-release 전체 연결

### Tasks

1. 단계별 실행 상태 저장
2. 전 단계 성공 여부에 따라 다음 단계 추천
3. 승인 포인트 추가
4. 최종 배포 요약 리포트 생성

### Deliverable

- 릴리즈 전체 흐름 오케스트레이션

---

## Phase 4. Operational Intelligence

목표: 단순 실행 자동화를 넘어 운영 보조로 확장

### Tasks

1. 실패 유형 분류
2. 실패 프로젝트만 재실행 제안
3. 릴리즈 노트 요약 생성
4. 운영 히스토리 축적 및 회고 문서화

### Deliverable

- 운영 보조형 Release Assistant

---

## 7. Concrete PoC Proposal

가장 먼저 해볼 PoC는 아래 조합을 추천한다.

### PoC Scope

- 메신저: Teams 우선 검토
- 대상 단계: pre-release
- 입력 방식: 대화형
- 출력 방식:
  - 메신저 요약
  - 기존 Teams 카드
  - Markdown 로그

### PoC Conversation Example

```text
User: 오늘 release 브랜치 생성 시작
OpenClaw: 생성할 브랜치명을 입력해 주세요.
User: release/202603061
OpenClaw: 기준 브랜치는 main으로 진행할까요?
User: 응
OpenClaw: 대상 프로젝트를 선택해 주세요. (fims-front, fims-api-service, report ...)
User: us-fims-front, us-fims-api-service, us-fims-report
OpenClaw: 검증 완료. 브랜치 생성을 시작합니다.
OpenClaw: 3개 프로젝트 중 3개 성공. Teams에 요약을 전송했습니다.
```

### Why this PoC first

- 가장 자주 쓰는 시작 단계
- 성공 여부가 명확함
- 사용자 체감 효과가 빠름
- 이후 release/post-release로 확장하기 쉬움

---

## 8. Recommended Next Actions

1. 메신저 후보를 Teams 중심으로 먼저 검토
2. `glab-release-flow`에 JSON 출력 옵션 필요 여부 결정
3. OpenClaw PoC 범위를 pre-release 한 단계로 제한
4. 메신저 입력 UX와 승인 방식 정의
5. 설치 후 실제 대화 스크립트 초안 작성

---

## 9. One-line Summary

`glab-release-flow`가 릴리즈 실행 엔진이라면, OpenClaw는 릴리즈 절차를 안내하고 검증하고 보고하는 운영 오케스트레이터로 확장할 수 있다.
