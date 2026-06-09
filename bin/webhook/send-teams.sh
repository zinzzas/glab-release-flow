#!/bin/bash
# Teams 웹훅 알림 공통 스크립트
# 사용: RESULT_LINES="<JSON 배열>" 또는 RESULT_LINES_FILE=/path [YAML_FILE=/path] [TEAMS_DRY_RUN=1] bash send-teams.sh
# - RESULT_LINES 또는 RESULT_LINES_FILE: TextBlock JSON 배열. __LINES__ 자리로 치환. (파일 사용 시 대용량/한글 안전)
# - YAML_FILE: variables.yml 경로 (미지정 시 스크립트 기준 ../../config/variables.yml)
# - TEAMS_DRY_RUN=1: 실제 전송 생략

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
YAML_FILE="${YAML_FILE:-$SCRIPT_DIR/../../config/variables.yml}"

[ -f "$YAML_FILE" ] || { echo "⚠️  variables.yml 없음: $YAML_FILE"; exit 0; }

BASE_DIR=$(get_yaml_value "$YAML_FILE" "base_dir")
webhook=$(get_yaml_value "$YAML_FILE" "teams_webhook_url")
[ -n "${TEAMS_WEBHOOK_URL:-}" ] && webhook="$TEAMS_WEBHOOK_URL"
[ -z "$webhook" ] && { echo "⚠️  teams_webhook_url이 비어있습니다."; exit 0; }

template_name=$(get_yaml_value "$YAML_FILE" "teams_template_file")
[ -z "$template_name" ] && template_name="teams_card_template.json"
template_path="$BASE_DIR/config/$template_name"
[ -f "$template_path" ] || { echo "⚠️  Teams 템플릿 없음: $template_path"; exit 0; }

if [ -n "${RESULT_LINES_FILE:-}" ] && [ -f "$RESULT_LINES_FILE" ]; then
  RESULT_LINES=$(cat "$RESULT_LINES_FILE")
fi
[ -n "${RESULT_LINES:-}" ] || { echo "⚠️  RESULT_LINES(또는 RESULT_LINES_FILE)가 비어있어 Teams 알림을 건너뜁니다."; exit 0; }

if ! command -v curl >/dev/null 2>&1; then
  echo "⚠️  curl을 찾을 수 없습니다. 알림을 건너뜁니다."
  exit 0
fi

template_content=$(cat "$template_path")
payload_file=$(mktemp)
printf '%s' "${template_content//__LINES__/$RESULT_LINES}" > "$payload_file"

if [ "${TEAMS_DRY_RUN:-}" = "1" ]; then
  echo "🔎 DRY RUN: Teams 웹훅 전송 생략"
  rm -f "$payload_file"
  exit 0
fi

if curl -s -S -X POST -H "Content-Type: application/json" -d "@$payload_file" "$webhook"; then
  echo ""
  echo "✅ Teams 알림 전송 완료"
else
  echo "⚠️ Teams 웹훅 전송 실패 (curl 종료코드: $?)"
  rm -f "$payload_file"
  exit 1
fi
rm -f "$payload_file"
