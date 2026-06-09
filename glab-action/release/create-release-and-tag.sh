#!/bin/bash
# GitLab Release 생성 자동화 스크립트 (MR 기반 자동 릴리즈 노트 포함)
# 사용법: ./run-create-release-and-tag.sh <tag_name> <branch_name>

TAG_NAME=$1
BRANCH_NAME=$2
DRY_RUN=${DRY_RUN:-0}

if [ -z "$TAG_NAME" ] || [ -z "$BRANCH_NAME" ]; then
  echo "❌ 오류: 태그명과 브랜치명을 모두 입력해야 합니다."
  echo "💡 사용 예시: ./run-create-release-and-tag.sh v$(date +%Y.%m.%d).1 release/$(date +%Y%m%d)1"
  exit 1
fi

echo "🏷️ 태그명: $TAG_NAME"
echo "🌿 브랜치명: $BRANCH_NAME"

# 브랜치 최신화
echo "🔄 브랜치 최신화 중..."
git fetch origin "$BRANCH_NAME" || { echo "❌ 원격 fetch 실패"; exit 1; }
git checkout "$BRANCH_NAME" >/dev/null 2>&1 || { echo "❌ 브랜치 이동 실패"; exit 1; }
git pull origin "$BRANCH_NAME" || { echo "❌ 브랜치 최신화 실패"; exit 1; }
git fetch --tags --prune 2>/dev/null || true

# 현재 브랜치 HEAD SHA 계산 (태그 명확 매핑용)
HEAD_SHA=$(git rev-parse "$BRANCH_NAME" 2>/dev/null)
echo "🔗 브랜치 HEAD: $BRANCH_NAME @ ${HEAD_SHA}"

# 마지막 태그 가져오기 (없을 경우 빈값)
LAST_TAG=$(git describe --tags --abbrev=0 2>/dev/null)
echo "🕓 마지막 태그: ${LAST_TAG:-없음}"

# 이전(바로 직전) 태그 계산: 마지막 태그가 현재 태그와 동일하면 그 이전 태그 사용
PREV_TAG=""
if [ -n "$LAST_TAG" ]; then
  if [ "$LAST_TAG" = "$TAG_NAME" ]; then
    PREV_TAG=$(git for-each-ref --sort=-taggerdate --format '%(refname:short)' refs/tags | grep -v "^${TAG_NAME}$" | head -n 1)
  else
    PREV_TAG="$LAST_TAG"
  fi
fi
echo "⏮️ 기준 이전 태그: ${PREV_TAG:-없음}"

# 릴리즈 범위 계산: 이전 태그와 브랜치의 공통 조상부터 브랜치 HEAD까지
BASE_COMMIT=""
RANGE=""
if [ -n "$PREV_TAG" ]; then
  BASE_COMMIT=$(git merge-base "$PREV_TAG" "$BRANCH_NAME" 2>/dev/null || true)
  if [ -z "$BASE_COMMIT" ]; then
    BASE_COMMIT=$(git rev-list --max-parents=0 "$BRANCH_NAME" | tail -n 1)
  fi
  RANGE="${BASE_COMMIT}..${BRANCH_NAME}"
  echo "🔎 MR/커밋 내역 수집 중  (범위: ${RANGE})"
  echo "📌 기준 커밋(BASE_COMMIT): ${BASE_COMMIT}"
else
  RANGE="$BRANCH_NAME"
  echo "🔎 MR/커밋 내역 수집 중  (범위: 브랜치 전체: ${BRANCH_NAME})"
fi

echo "📝 릴리즈 노트 생성 중..."
NOTES_FILE=$(mktemp)

# 제외할 패턴: 'main'으로 머지된 커밋
# - 예: "Merge branch 'release/202511131' into 'main'"
# - 예: "Merge branch 'release/202511131' into main" (따옴표 없는 경우도 포함)
EXCLUDE_MERGE_MAIN_REGEX="Merge branch 'release/[^']+' into 'main'|Merge branch 'release/[^ ]+' into main"

# 1) MR 번호 추출: release 라인의 first-parent 로그를 우선 사용하고, main으로 머지된 커밋은 제외
#    - first-parent는 릴리즈 라인을 따라가며 병합 커밋을 보여줌
#    - 커밋 메시지 전체에서 '!<번호>' 패턴 탐색
RAW_MR_LOG=$(mktemp)
git log "$RANGE" --first-parent --pretty=format:"%h%n%s%n%b%n----" > "$RAW_MR_LOG" || true
FILTERED_MR_LOG=$(mktemp)
grep -v -E "$EXCLUDE_MERGE_MAIN_REGEX" "$RAW_MR_LOG" > "$FILTERED_MR_LOG" || true

# 1-0) 필터된 로그에서 MR 번호 추출 (!<번호> 패턴), 중복 제거
grep -Eo '!([0-9]+)' "$FILTERED_MR_LOG" | sort -u > /tmp/mr_list.txt || true

# 1-0-β) API 기반 보강 필터:
#   - 릴리즈 브랜치에 병합된 MR 목록을 가져와 교집합 수행 (정확도 향상)
#   - main 타깃 MR 목록은 별도로 수집해 제거 (안전망)
RELEASE_MR_IDS=$(mktemp)
MAIN_MR_IDS=$(mktemp)
glab mr list --state merged --target-branch "$BRANCH_NAME" --per-page 200 \
  --json iid --template "{{range .}}{{printf \"!%d\" .iid}}{{\"\n\"}}{{end}}" 2>/dev/null > "$RELEASE_MR_IDS" || true
glab mr list --state merged --target-branch main --per-page 200 \
  --json iid --template "{{range .}}{{printf \"!%d\" .iid}}{{\"\n\"}}{{end}}" 2>/dev/null > "$MAIN_MR_IDS" || true

# 교집합: 릴리즈 타깃 MR이 존재하면 해당 집합으로 제한
RELEASE_LIST_COUNT=$(wc -l < "$RELEASE_MR_IDS" 2>/dev/null || echo 0)
if [ "$RELEASE_LIST_COUNT" -gt 0 ]; then
  TMP_INTERSECT=$(mktemp)
  grep -Fx -f "$RELEASE_MR_IDS" /tmp/mr_list.txt > "$TMP_INTERSECT" || true
  mv "$TMP_INTERSECT" /tmp/mr_list.txt
fi

# 차집합: main 타깃 MR은 제거
if [ -s "$MAIN_MR_IDS" ]; then
  TMP_DIFF=$(mktemp)
  grep -v -Fx -f "$MAIN_MR_IDS" /tmp/mr_list.txt > "$TMP_DIFF" || true
  mv "$TMP_DIFF" /tmp/mr_list.txt
fi

RELEASE_LIST_COUNT_AFTER=$(wc -l < /tmp/mr_list.txt 2>/dev/null || echo 0)
grep -Eo '!([0-9]+)' "$FILTERED_MR_LOG" | sort -u > /tmp/mr_list.txt || true

# 1-1) MR 타겟 브랜치가 'main'인 경우만 제외하고, 나머지는 포함
TMP_MR_FILTERED=$(mktemp)
> "$TMP_MR_FILTERED"
if [ -s /tmp/mr_list.txt ]; then
  while read -r MR; do
    MR_TARGET=$(glab mr view "${MR#!}" --json targetBranch,target_branch \
      --template "{{if .targetBranch}}{{.targetBranch}}{{else}}{{.target_branch}}{{end}}" 2>/dev/null)
    if [ -z "$MR_TARGET" ] || [ "$MR_TARGET" != "main" ]; then
      echo "$MR" >> "$TMP_MR_FILTERED"
    fi
  done < /tmp/mr_list.txt
  mv "$TMP_MR_FILTERED" /tmp/mr_list.txt
fi

RAW_COMMIT_LOG=$(mktemp)
git log "$RANGE" --first-parent --pretty=format:"%h %s" > "$RAW_COMMIT_LOG" || true
grep -v -E "$EXCLUDE_MERGE_MAIN_REGEX" "$RAW_COMMIT_LOG" | grep -v " into 'main'" | grep -v " into main" > /tmp/commit_list.txt || true

MR_COUNT=$(wc -l < /tmp/mr_list.txt 2>/dev/null || echo 0)
COMMIT_COUNT=$(wc -l < /tmp/commit_list.txt 2>/dev/null || echo 0)
TOTAL_BEFORE_MR=$(grep -Eo '!([0-9]+)' "$RAW_MR_LOG" | sort -u | wc -l | tr -d ' ' || echo 0)
TOTAL_BEFORE_COMMITS=$(wc -l < "$RAW_COMMIT_LOG" 2>/dev/null || echo 0)
echo "📊 디버그: (필터 전) MR=${TOTAL_BEFORE_MR}, 커밋=${TOTAL_BEFORE_COMMITS} / (필터 후) MR=${MR_COUNT}, 커밋=${COMMIT_COUNT}"

if [ -s /tmp/mr_list.txt ]; then
  echo "📦 병합된 MR 목록:" >> "$NOTES_FILE"
  echo "" >> "$NOTES_FILE"
  while read -r MR; do
    MR_INFO=$(glab mr view "${MR#!}" --json title --template "{{.title}}" 2>/dev/null)
    echo "- MR ${MR}: ${MR_INFO}" >> "$NOTES_FILE"
  done < /tmp/mr_list.txt
else
  echo "ℹ️ 병합된 MR 내역이 없습니다." >> "$NOTES_FILE"
fi

echo "" >> "$NOTES_FILE"
echo "🧰 커밋 목록:" >> "$NOTES_FILE"
if [ -s /tmp/commit_list.txt ]; then
  sed 's/^/- /' /tmp/commit_list.txt >> "$NOTES_FILE"
else
  echo "- (신규 커밋 없음)" >> "$NOTES_FILE"
fi

echo "" >> "$NOTES_FILE"
echo "📅 릴리즈 일시: $(date '+%Y-%m-%d %H:%M:%S')" >> "$NOTES_FILE"
echo "💬 자동 생성 릴리즈: ${TAG_NAME}" >> "$NOTES_FILE"

echo "🗒️ 릴리즈 노트 미리보기:"
cat "$NOTES_FILE"
echo "─────────────────────────"

if [ "$DRY_RUN" = "1" ]; then
  echo "🧪 드라이런 모드: 태그/릴리즈 생성을 건너뜁니다."
  rm -f "$NOTES_FILE" /tmp/mr_list.txt /tmp/commit_list.txt "$RAW_MR_LOG" "$FILTERED_MR_LOG" "$RAW_COMMIT_LOG"
  exit 0
fi

LOCAL_TAG_SHA=$(git rev-parse "$TAG_NAME" 2>/dev/null || true)
REMOTE_HAS_TAG=$(git ls-remote --tags origin | grep -q "refs/tags/$TAG_NAME$" && echo yes || echo no)

if [ "$REMOTE_HAS_TAG" = "yes" ]; then
  echo "⚠️  원격에 태그 '$TAG_NAME' 이미 존재합니다. 최신 브랜치 HEAD로 강제 갱신합니다."
  git tag -d "$TAG_NAME" 2>/dev/null || true
  git tag -a "$TAG_NAME" "$HEAD_SHA" -m "Release $TAG_NAME (자동 생성)" || { echo "❌ 태그 재생성 실패"; exit 1; }
  echo "📤 태그를 원격으로 force push 중..."
  git push origin "$TAG_NAME" --force || { echo "❌ 태그 force push 실패"; exit 1; }
else
  if git tag -l | grep -q "^${TAG_NAME}$"; then
    echo "🔄 로컬 태그 '$TAG_NAME'를 최신 브랜치 HEAD로 갱신합니다."
    git tag -d "$TAG_NAME" 2>/dev/null || true
  fi
  echo "🌱 로컬 annotated 태그 생성 중: $TAG_NAME @ $HEAD_SHA"
  git tag -a "$TAG_NAME" "$HEAD_SHA" -m "Release $TAG_NAME (자동 생성)" || { echo "❌ 태그 생성 실패"; exit 1; }
  echo "📤 태그를 원격으로 push 중..."
  git push origin "$TAG_NAME" || { echo "❌ 태그 push 실패"; exit 1; }
fi

NEW_LOCAL_TAG_SHA=$(git rev-parse "$TAG_NAME" 2>/dev/null || echo "(not found)")
echo "🧾 태그 매핑 확인: $TAG_NAME → ${NEW_LOCAL_TAG_SHA} (HEAD=${HEAD_SHA})"

echo "🚀 릴리즈 생성 중..."
if glab release create "$TAG_NAME" \
  --name "Release $TAG_NAME" \
  --notes-file "$NOTES_FILE"; then
  echo "✅ 릴리즈 생성 완료: $TAG_NAME"
else
  echo "❌ 릴리즈 생성 실패: $TAG_NAME"
  echo "🔎 glab 버전:" ; glab --version 2>/dev/null || true
  exit 1
fi

rm -f "$NOTES_FILE" /tmp/mr_list.txt /tmp/commit_list.txt "$RAW_MR_LOG" "$FILTERED_MR_LOG" "$RAW_COMMIT_LOG"
