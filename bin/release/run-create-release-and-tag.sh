#!/bin/bash
# GitLab Release 생성 다중 프로젝트 자동화 스크립트

# 이 스크립트는 GitLab Release 브랜치를 생성합니다.

# 사용 방법:
# 1. 이 스크립트를 실행합니다.
# 2. 생성할 Release Tag 를 입력하세요 (예: v2025.11.12.1)
# 3. 태그를 생성할 브랜치명을 입력하세요 (예: main 또는 release/202511031).
# 4. 선택한 프로젝트에 대해 Release Note 및 Tag를 생성하고 Remote에 Push합니다.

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
SCRIPT_NAME="glab-action/release/create-release-and-tag.sh"

read -p "🏷️ 생성할 태그명을 입력하세요 (예: v$(date +%Y.%m.%d).1): " INPUT_TAG
if [ -z "$INPUT_TAG" ]; then
  echo "❌ 오류: 태그명을 입력하지 않았습니다."
  exit 1
fi

read -p "🌿 태그를 생성할 브랜치명을 입력하세요 (예: main 또는 release/$(date +%Y%m%d)1): " INPUT_BRANCH
if [ -z "$INPUT_BRANCH" ]; then
  echo "❌ 오류: 브랜치명을 입력하지 않았습니다."
  exit 1
fi

# 기본 프로젝트 목록 가져오기
BASE_PROJECTS=()
while IFS= read -r __item; do
    [ -n "$__item" ] && BASE_PROJECTS+=("$__item")
done < <(get_yaml_array "$YAML_FILE" "base_projects")

echo ""
echo "──────────── 1. 프로젝트 선택 ────────────"
for i in "${!BASE_PROJECTS[@]}"; do
    echo "$((i+1)). ${BASE_PROJECTS[i]}"
done
echo ""

read -p "🎯 Release 생성할 프로젝트 번호를 선택하세요 (예: 1 2 3): " INPUT_PROJECTS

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

echo "────── GitLab Release 생성 자동화 시작 ──────"

if [ ! -f "$BASE_DIR/$SCRIPT_NAME" ]; then
  echo "❌ 오류: $SCRIPT_NAME 파일을 찾을 수 없습니다."
  echo "📍 위치: $BASE_DIR/$SCRIPT_NAME"
  exit 1
fi
echo "✅ glab 스크립트 확인: $BASE_DIR/$SCRIPT_NAME"

# 성공/실패 카운터 초기화
SUCCESS_COUNT=0
FAILURE_COUNT=0
FAILED_PROJECTS=()

for project in "${SELECTED_PROJECTS[@]}"; do
  project_path="$PROJECTS_DIR/$project"
  echo ""
  echo "🔄 처리 중: $project"
  echo "📂 경로: $project_path"

  if [ ! -d "$project_path" ]; then
    echo "⚠️  경고: $project 디렉토리가 존재하지 않습니다. 건너뜁니다..."
    continue
  fi

  cd "$project_path" || {
    echo "❌ 오류: $project 디렉토리로 이동 실패"
    continue
  }

  echo "📍 현재 위치: $(pwd)"

  if [ ! -d ".git" ]; then
    echo "⚠️  경고: $project는 Git 저장소가 아닙니다. 건너뜁니다..."
    continue
  fi

  echo "🚀 Release 생성 스크립트 실행 중..."
  if bash "$BASE_DIR/$SCRIPT_NAME" "$INPUT_TAG" "$INPUT_BRANCH"; then
    echo "✅ $project: 릴리즈 생성 완료"
    ((SUCCESS_COUNT++))
  else
    echo "❌ $project: 릴리즈 생성 실패"
    ((FAILURE_COUNT++))
    FAILED_PROJECTS+=("$project")
  fi

  echo "───────────────────────────────"
done

echo ""
if [ ${FAILURE_COUNT} -eq 0 ]; then
  echo "🎉 모든 프로젝트 Release 생성 성공!"
  echo "📊 결과: 성공 ${SUCCESS_COUNT}건"
else
  echo "⚠️  일부 프로젝트에서 Release 생성 실패"
  echo "📊 결과: 성공 ${SUCCESS_COUNT}건, 실패 ${FAILURE_COUNT}건"
  echo ""
  echo "❌ 실패한 프로젝트 목록:"
  for failed_project in "${FAILED_PROJECTS[@]}"; do
      echo "  - $failed_project"
  done
fi

# Teams 웹훅 요약 전송
summary_release() {
  echo "📊 **Release 생성 요약**"
  echo "태그: $INPUT_TAG"
  echo "브랜치: $INPUT_BRANCH"
  if [ "$SUCCESS_COUNT" -gt 0 ]; then
    echo "성공 ($SUCCESS_COUNT):"
    for p in "${SELECTED_PROJECTS[@]}"; do
      if [[ " ${FAILED_PROJECTS[*]} " != *" $p "* ]]; then echo "- $p"; fi
    done
  fi
  if [ "$FAILURE_COUNT" -gt 0 ]; then
    echo "실패 ($FAILURE_COUNT):"
    for p in "${FAILED_PROJECTS[@]}"; do echo "- $p"; done
  fi
}
SUM_TMP=$(mktemp)
LINES_FILE=$(mktemp)
summary_release > "$SUM_TMP"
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
