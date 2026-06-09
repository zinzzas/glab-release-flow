#!/bin/bash

# GitLab Merge Request 자동 생성 스크립트
# 사용법: ./run-merge-release-to-main.sh --source-branch <source_branch> --target-branch <target_branch> [--label <label>] [--title <title>] [--description <description>]

# 인자 파싱: --source-branch, --target-branch, --label, --title, --description
SOURCE_BRANCH=""
TARGET_BRANCH=""
MR_LABEL=""
MR_TITLE=""
MR_DESCRIPTION=""

ARGS=("$@")
idx=0
while [[ $idx -lt ${#ARGS[@]} ]]; do
  arg="${ARGS[$idx]}"
  case "$arg" in
    --source-branch)
      SOURCE_BRANCH="${ARGS[$((idx+1))]}"; idx=$((idx+2));;
    --target-branch)
      TARGET_BRANCH="${ARGS[$((idx+1))]}"; idx=$((idx+2));;
    --label)
      MR_LABEL="${ARGS[$((idx+1))]}"; idx=$((idx+2));;
    --title)
      MR_TITLE="${ARGS[$((idx+1))]}"; idx=$((idx+2));;
    --description)
      MR_DESCRIPTION="${ARGS[$((idx+1))]}"; idx=$((idx+2));;
    *)
      # 포지셔널 인자 대응 (하위 호환): source, target, label, title, description 순서
      if [[ -z "$SOURCE_BRANCH" && "$arg" != --* ]]; then
        SOURCE_BRANCH="$arg"
      elif [[ -z "$TARGET_BRANCH" && "$arg" != --* ]]; then
        TARGET_BRANCH="$arg"
      elif [[ -z "$MR_LABEL" && "$arg" != --* ]]; then
        MR_LABEL="$arg"
      elif [[ -z "$MR_TITLE" && "$arg" != --* ]]; then
        MR_TITLE="$arg"
      elif [[ -z "$MR_DESCRIPTION" && "$arg" != --* ]]; then
        MR_DESCRIPTION="$arg"
      fi
      idx=$((idx+1));;
  esac
done

# 필수 값 검증
SOURCE_BRANCH=$(echo "$SOURCE_BRANCH" | sed 's/^ *//;s/ *$//')
TARGET_BRANCH=$(echo "$TARGET_BRANCH" | sed 's/^ *//;s/ *$//')
if [ -z "${SOURCE_BRANCH:-}" ] || [ -z "${TARGET_BRANCH:-}" ]; then
  echo "❌ 오류: source/target 브랜치가 필요합니다."
  echo "💡 예시: --source-branch develop --target-branch main"
  exit 1
fi

# 브랜치명 유효성 검사
if ! [[ "$SOURCE_BRANCH" =~ ^[A-Za-z0-9._/\-]+$ ]]; then
  echo "❌ 오류: SOURCE 브랜치명에 허용되지 않은 문자가 포함되어 있습니다: '$SOURCE_BRANCH'"
  exit 1
fi
if ! [[ "$TARGET_BRANCH" =~ ^[A-Za-z0-9._/\-]+$ ]]; then
  echo "❌ 오류: TARGET 브랜치명에 허용되지 않은 문자가 포함되어 있습니다: '$TARGET_BRANCH'"
  exit 1
fi

# 기본값 채우기
if [ -z "${MR_TITLE:-}" ]; then
  MR_TITLE="Merge ${SOURCE_BRANCH} -> ${TARGET_BRANCH}"
fi
if [ -z "${MR_DESCRIPTION:-}" ]; then
  MR_DESCRIPTION="Auto-created MR: ${SOURCE_BRANCH} to ${TARGET_BRANCH}"
fi
if [ -z "${MR_LABEL:-}" ]; then
  MR_LABEL="${TARGET_BRANCH}::release"
fi

echo "🔎 디버그(merge-release-to-main.sh): source='$SOURCE_BRANCH', target='$TARGET_BRANCH'" >&2

glab mr create \
  --source-branch "$SOURCE_BRANCH" \
  --target-branch "$TARGET_BRANCH" \
  --label "$MR_LABEL" \
  --title "$MR_TITLE" \
  --description "$MR_DESCRIPTION"