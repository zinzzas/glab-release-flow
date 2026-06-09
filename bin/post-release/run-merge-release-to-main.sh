#!/bin/bash
# GitLab Release 생성 다중 프로젝트 자동화 스크립트

# 이 스크립트는 GitLab release 브랜치를 main 브랜치에 병합합니다.

# 사용 방법:
# 1. 이 스크립트를 실행합니다.
# 2. 병합할 브랜치명을 입력하세요 (예: release/202511031).
# 3. 병합할 대상 브랜치명을 입력하세요 (예: main 또는 release/202511031).
# 4. 처리할 프로젝트를 선택하세요.
# 5. 선택한 프로젝트에 대해 release 브랜치를 main 브랜치에 병합합니다.

get_yaml_value() {
    awk -v k="$2" '
      BEGIN{IGNORECASE=1}
      $0 ~ "^[[:space:]]*" k "[[:space:]]*:" {
        val=$0
        sub("^[^:]*:[[:space:]]*", "", val)
        gsub(/^[[:space:]]*"/, "", val)
        gsub(/"[[:space:]]*$/, "", val)
        gsub(/^[[:space:]]*/, "", val)
        gsub(/[[:space:]]*$/, "", val)
        print val
        exit
      }' "$1"
}
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# variables.yml 를 현재 폴더 기준으로 찾기
if [ -f "$SCRIPT_DIR/variables.yml" ]; then
  YAML_FILE="$SCRIPT_DIR/variables.yml"
elif [ -f "$SCRIPT_DIR/../variables.yml" ]; then
  YAML_FILE="$SCRIPT_DIR/../variables.yml"
elif [ -f "$SCRIPT_DIR/../../config/variables.yml" ]; then
  YAML_FILE="$SCRIPT_DIR/../../config/variables.yml"
else
  echo "❌ variables.yml 파일을 찾을 수 없습니다. 현재 기준: $SCRIPT_DIR"
  exit 1
fi

BASE_DIR=$(get_yaml_value "$YAML_FILE" "base_dir")
PROJECTS_DIR=$(get_yaml_value "$YAML_FILE" "project_dir")
if [ -z "$BASE_DIR" ] || [ -z "$PROJECTS_DIR" ]; then
  echo "❌ 오류: 설정 파일에서 base_dir 또는 project_dir을 읽지 못했습니다."
  exit 1
fi
echo "🔧 BASE_DIR: $BASE_DIR"
echo "🔧 PROJECTS_DIR: $PROJECTS_DIR"

get_yaml_array() {
    awk -v k="$2" '
      BEGIN{found=0}
      $0 ~ "^[[:space:]]*" k "[[:space:]]*:" {found=1; next}
      found && $0 ~ "^[[:space:]]*-" {
        val=$0
        sub(/^[[:space:]]*-[[:space:]]*/, "", val)
        gsub(/^[[:space:]]*"/, "", val)
        gsub(/"[[:space:]]*$/, "", val)
        gsub(/^[[:space:]]*/, "", val)
        gsub(/[[:space:]]*$/, "", val)
        print val
        next
      }
      found && $0 !~ "^[[:space:]]*-" && $0 !~ "^[[:space:]]*$" {exit}
    ' "$1"
}

BASE_PROJECTS=()
while IFS= read -r __item; do
    [ -n "$__item" ] && BASE_PROJECTS+=("$__item")
done < <(get_yaml_array "$YAML_FILE" "base_projects")

SCRIPT_NAME="glab-action/post-release/merge-release-to-main.sh"

# 프로젝트 선택 메뉴 출력
echo ""
echo "──────────── 1. 프로젝트 선택 ────────────"
for i in "${!BASE_PROJECTS[@]}"; do
    echo "$((i+1)). ${BASE_PROJECTS[i]}"
done
echo ""

# 프로젝트 번호 입력 받기
read -p "🎯 Merge Request 생성할 프로젝트 번호를 선택하세요 (예: 1 2 3): " INPUT_PROJECTS

# 선택된 번호를 배열로 변환
SELECTED_PROJECTS=()
for num in $INPUT_PROJECTS; do
    if [[ "$num" =~ ^[0-9]+$ ]] && (( num >= 1 && num <= ${#BASE_PROJECTS[@]} )); then
        SELECTED_PROJECTS+=("${BASE_PROJECTS[num-1]}")
    else
        echo "⚠️ 경고: 잘못된 번호 '$num'은(는) 무시됩니다."
    fi
done

if [ ${#SELECTED_PROJECTS[@]} -eq 0 ]; then
    echo "❌ 오류: 유효한 프로젝트를 선택하지 않았습니다."
    exit 1
fi

echo ""
echo "✅ 선택된 프로젝트:"
for p in "${SELECTED_PROJECTS[@]}"; do
    echo "  - $p"
done
echo ""

echo "──────────── 2. GitLab MR 생성 시작 ────────────"

# 1. 스크립트 존재 여부 확인
if [ ! -f "$BASE_DIR/$SCRIPT_NAME" ]; then
    echo "❌ 오류: $SCRIPT_NAME 파일을 찾을 수 없습니다."
    echo "📍 위치: $BASE_DIR/$SCRIPT_NAME"
    exit 1
fi

echo "✅ glab 스크립트 확인: $BASE_DIR/$SCRIPT_NAME"

read -r -p "🔀 SOURCE 브랜치를 입력하세요 (예: release/$(date +%Y%m%d)1): " SOURCE_BRANCH
read -r -p "🔀 TARGET 브랜치를 입력하세요 (예: main): " TARGET_BRANCH
read -r -p "🔀 MR 라벨을 입력하세요 (예: main::release, main::hotfix): " MR_LABEL
read -r -p "🔀 MR 제목을 입력하세요 (예: 운영 배포 ($SOURCE_BRANCH)): " MR_TITLE
read -r -p "🔀 MR 설명을 입력하세요 (예: sync with $SOURCE_BRANCH): " MR_DESCRIPTION

# 입력 항목 검증
if [ -z "$SOURCE_BRANCH" ] || [ -z "$TARGET_BRANCH" ] || [ -z "$MR_LABEL" ] || [ -z "$MR_TITLE" ] || [ -z "$MR_DESCRIPTION" ]; then
    echo "❌ 모든 항목을 입력해야 합니다. 스크립트를 종료합니다."
    exit 1
fi

# 브랜치명 트림 및 유효성 검사 (허용 문자: 영문/숫자/.-_/ 및 슬래시)
SOURCE_BRANCH=$(echo "$SOURCE_BRANCH" | sed 's/^ *//;s/ *$//')
TARGET_BRANCH=$(echo "$TARGET_BRANCH" | sed 's/^ *//;s/ *$//')
if ! [[ "$SOURCE_BRANCH" =~ ^[A-Za-z0-9._/\-]+$ ]]; then
    echo "❌ 오류: SOURCE 브랜치명에 허용되지 않은 문자가 포함되어 있습니다: '$SOURCE_BRANCH'"
    exit 1
fi
if ! [[ "$TARGET_BRANCH" =~ ^[A-Za-z0-9._/\-]+$ ]]; then
    echo "❌ 오류: TARGET 브랜치명에 허용되지 않은 문자가 포함되어 있습니다: '$TARGET_BRANCH'"
    exit 1
fi

# 2. 각 프로젝트별로 스크립트 실행
SUCCESS_COUNT=0
FAIL_COUNT=0
SUCCESS_PROJECTS=()
SUCCESS_LINKS=()

for project in "${SELECTED_PROJECTS[@]}"; do
    project_path="$PROJECTS_DIR/$project"
    
    echo ""
    echo "🔄 처리 중: $project"
    echo "📂 경로: $project_path"
    
    # 프로젝트 디렉토리 존재 확인
    if [ ! -d "$project_path" ]; then
        echo "⚠️  경고: $project 디렉토리가 존재하지 않습니다. 건너뛰기..."
        continue
    fi
    
    # 프로젝트 디렉토리로 이동
    cd "$project_path" || {
        echo "❌ 오류: $project 디렉토리로 이동할 수 없습니다."
        continue
    }
    
    # 현재 디렉토리 확인
    echo "📍 현재 위치: $(pwd)"
    
    # Git 저장소 확인
    if [ ! -d ".git" ]; then
        echo "⚠️  경고: $project는 Git 저장소가 아닙니다. 건너뛰기..."
        continue
    fi
    
    # 스크립트 실행
    echo "🚀 스크립트 실행 중..."
    echo "🔎 디버그: source='$SOURCE_BRANCH', target='$TARGET_BRANCH'"
    TMP_OUT=$(mktemp)
    if bash "$BASE_DIR/$SCRIPT_NAME" --source-branch "$SOURCE_BRANCH" --target-branch "$TARGET_BRANCH" --title "$MR_TITLE" --label "$MR_LABEL" --description "$MR_DESCRIPTION" | tee "$TMP_OUT"; then
        echo "✅ $project: MR 생성 성공 $SOURCE_BRANCH → $TARGET_BRANCH"
        MR_LINK=$(grep -Eo 'https?://[^ ]*/-/merge_requests/[0-9]+' "$TMP_OUT" | head -n 1)
        SUCCESS_PROJECTS+=("$project")
        SUCCESS_LINKS+=("$MR_LINK")
        ((SUCCESS_COUNT++))
    else
        echo "❌ $project: MR 생성 실패 $SOURCE_BRANCH → $TARGET_BRANCH"
        ((FAIL_COUNT++))
    fi
    rm -f "$TMP_OUT"
    
done

echo ""
echo "🎉 모든 프로젝트 Merge Request 생성 완료! (총 ${SUCCESS_COUNT}개)"
echo "📍 GitLab 사이트로 이동하여 MR 내용을 확인 후 Merge 버튼을 클릭하세요."
if [ "$SUCCESS_COUNT" -gt 0 ]; then
    echo "🔗 생성된 MR 링크:"
    for i in "${!SUCCESS_PROJECTS[@]}"; do
        echo "- ${SUCCESS_PROJECTS[i]}: ${SUCCESS_LINKS[i]:-없음}"
    done
fi

if [ "$FAIL_COUNT" -gt 0 ]; then
    echo "❌ 실패: ${FAIL_COUNT}개"
fi

# Teams 웹훅 요약 전송
summary_merge() {
  echo "📊 **MR 생성 요약**"
  echo "소스 브랜치: $SOURCE_BRANCH"
  echo "대상 브랜치: $TARGET_BRANCH"
  echo "제목: $MR_TITLE"
  if [ "$SUCCESS_COUNT" -gt 0 ]; then
    echo "성공 ($SUCCESS_COUNT):"
    for p in "${SUCCESS_PROJECTS[@]}"; do echo "- $p"; done
  fi
  if [ "$FAIL_COUNT" -gt 0 ]; then
    echo "실패: $FAIL_COUNT개"
  fi
}
SUM_TMP=$(mktemp)
LINES_FILE=$(mktemp)
summary_merge > "$SUM_TMP"
cat "$SUM_TMP"
RESULT_LINES="["
first=1
while IFS= read -r line || [ -n "${line:-}" ]; do
  [ -z "$line" ] && continue
  esc=$(printf '%s' "$line" | awk 'BEGIN{RS="";}{gsub(/\\/,"\\\\"); gsub(/\"/,"\\\""); print}')
  [ "$first" -eq 1 ] && first=0 || RESULT_LINES="$RESULT_LINES,"
  RESULT_LINES="$RESULT_LINES{\"type\":\"TextBlock\",\"spacing\":\"None\",\"text\":\"$esc\",\"wrap\":false}"
done < "$SUM_TMP"
RESULT_LINES="$RESULT_LINES]"
printf '%s' "$RESULT_LINES" > "$LINES_FILE"
rm -f "$SUM_TMP"
export RESULT_LINES_FILE="$LINES_FILE"
[ -f "$BASE_DIR/bin/webhook/send-teams.sh" ] && bash "$BASE_DIR/bin/webhook/send-teams.sh" || true
rm -f "$LINES_FILE"