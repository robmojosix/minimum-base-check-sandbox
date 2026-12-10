#!/usr/bin/env bash
# Minimum base check (MOB-6305)
#
# Fails when the given commit is missing "fundamental changes" that have
# already been merged to the base branch. A fundamental change is any merged
# PR carrying the marker label (default: requires-rebase). The commit must
# contain every such PR's merge commit as an ancestor; otherwise the branch
# needs a rebase onto the base branch (or a merge of it).
#
# Usage:
#   GH_TOKEN=... GITHUB_REPOSITORY=owner/repo scripts/check-minimum-base.sh <head-sha>
#
# Environment:
#   GITHUB_REPOSITORY  owner/repo (required)
#   MARKER_LABEL       label that marks a fundamental PR (default: requires-rebase)
#   BASE_BRANCH        base branch to enforce against (default: main)
#   MARKED_PR_LIMIT    how many recent marked PRs to consider (default: 50)
set -euo pipefail

HEAD_SHA="${1:?usage: check-minimum-base.sh <head-sha>}"
REPO="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY must be set (owner/repo)}"
MARKER_LABEL="${MARKER_LABEL:-requires-rebase}"
BASE_BRANCH="${BASE_BRANCH:-main}"
MARKED_PR_LIMIT="${MARKED_PR_LIMIT:-50}"

marked_prs=$(gh pr list \
  --repo "$REPO" \
  --state merged \
  --base "$BASE_BRANCH" \
  --label "$MARKER_LABEL" \
  --limit "$MARKED_PR_LIMIT" \
  --json number,mergeCommit \
  --jq '.[] | select(.mergeCommit != null) | "\(.number) \(.mergeCommit.oid)"')

if [ -z "$marked_prs" ]; then
  echo "No merged PRs carry the '$MARKER_LABEL' label. Nothing to enforce."
  exit 0
fi

missing=""
while read -r pr_number merge_sha; do
  [ -z "$pr_number" ] && continue

  if ! git cat-file -e "${merge_sha}^{commit}" 2>/dev/null; then
    echo "Merge commit ${merge_sha} of PR #${pr_number} not found locally, fetching ${BASE_BRANCH}..."
    git fetch --no-tags origin "$BASE_BRANCH" >/dev/null 2>&1 || true
  fi

  if git merge-base --is-ancestor "$merge_sha" "$HEAD_SHA" 2>/dev/null; then
    echo "OK:      branch contains fundamental change #${pr_number} (${merge_sha})"
  else
    echo "MISSING: branch does not contain fundamental change #${pr_number} (${merge_sha})"
    missing="${missing} #${pr_number}"
  fi
done <<< "$marked_prs"

if [ -n "$missing" ]; then
  echo ""
  echo "This branch is behind fundamental change(s):${missing}."
  echo "Rebase onto ${BASE_BRANCH} (or merge it in / press 'Update branch' on the PR) and push."
  exit 1
fi

echo "Commit ${HEAD_SHA} contains all fundamental changes."
