#!/bin/bash
# GitLab Branch 생성 자동화 스크립트
# 사용법: ./run-create-release-branch.sh <new_branch> [base_branch]

NEW_BRANCH="$1"
BASE_BRANCH="${2:-main}"

if [ -z "$NEW_BRANCH" ]; then
  echo "❌ 오류: 생성할 브랜치명을 입력해야 합니다."
  echo "💡 사용 예시: ./run-create-release-branch.sh release/202511031 [base_branch]"
  exit 1
fi

# 브랜치명 유효성 검사(영문/숫자/.-_/ 및 슬래시)
if ! [[ "$NEW_BRANCH" =~ ^[A-Za-z0-9._/\-]+$ ]]; then
  echo "❌ 오류: 브랜치명에 허용되지 않은 문자가 포함되어 있습니다: '$NEW_BRANCH'"
  exit 1
fi

echo "🪄 생성할 브랜치명: $NEW_BRANCH"
echo "🌿 기준(base) 브랜치: $BASE_BRANCH"

# 기준 브랜치 최신화
echo "🔄 기준 브랜치 최신화 중..."
git fetch origin "$BASE_BRANCH" >/dev/null 2>&1 || true
git checkout "$BASE_BRANCH" >/dev/null 2>&1 || { echo "❌ 기준 브랜치로 이동 실패: $BASE_BRANCH"; exit 1; }
git pull origin "$BASE_BRANCH" || { echo "❌ 기준 브랜치 최신화 실패: $BASE_BRANCH"; exit 1; }

# 동일 브랜치 존재 여부 확인
if git show-ref --verify --quiet refs/heads/$NEW_BRANCH; then
  echo "⚠️  로컬에 동일한 브랜치($NEW_BRANCH})가 이미 존재합니다."
  echo "👉 기존 브랜치로 전환합니다."
  git checkout "$NEW_BRANCH"
else
  # 브랜치 생성
  echo "🌱 새 브랜치 생성 중..."
  git checkout -b "$NEW_BRANCH" || { echo "❌ 브랜치 생성 실패"; exit 1; }
fi

# 원격 push
echo "📤 원격 저장소로 브랜치 push..."
git push origin "$NEW_BRANCH" || { echo "❌ 브랜치 push 실패"; exit 1; }

echo "✅ 브랜치 생성 완료: $NEW_BRANCH"

