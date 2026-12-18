#!/usr/bin/env bash
# Safely switch to main, pull origin/main, and prune merged local branches.
# Never discards uncommitted changes or deletes unmerged / freshly-created branches.

set -euo pipefail

repo_root="$(git rev-parse --show-toplevel)"
cd "$repo_root"

git fetch --prune origin

current_branch="$(git branch --show-current)"
dirty="$(git status --porcelain)"

is_upstream_gone() {
  local branch="$1"
  git for-each-ref --format='%(upstream:track)' "refs/heads/$branch" | grep -q '^\[gone\]$'
}

is_pr_merged() {
  local branch="$1"
  if command -v gh >/dev/null 2>&1; then
    local state
    state="$(gh pr view "$branch" --json state --jq .state 2>/dev/null || true)"
    [[ "$state" == "MERGED" ]]
    return
  fi
  return 1
}

is_branch_merged_and_done() {
  local branch="$1"
  # Confirmed merged PR on GitHub (handles merge commits, squash, and rebase)
  if is_pr_merged "$branch"; then
    echo "pr"
    return 0
  fi
  # Remote branch was deleted (upstream gone) and all commits are in origin/main
  if is_upstream_gone "$branch" && git merge-base --is-ancestor "$branch" origin/main 2>/dev/null; then
    echo "git"
    return 0
  fi
  return 1
}

if [[ -n "$current_branch" && "$current_branch" != "main" && "$current_branch" != "gh-pages" ]]; then
  merge_kind="$(is_branch_merged_and_done "$current_branch" || true)"

  if [[ -n "$merge_kind" ]]; then
    if [[ -n "$dirty" ]]; then
      echo "Branch '$current_branch' is merged into main, but working tree has uncommitted changes."
      echo "Skipping automatic switch/delete so no work is lost."
      exit 1
    fi

    echo "Branch '$current_branch' has been merged into main. Switching to main..."
    git checkout main
    git pull --ff-only origin main

    if git merge-base --is-ancestor "$current_branch" origin/main 2>/dev/null; then
      git branch -d "$current_branch"
    else
      # Squash-merged PR confirmed by GitHub CLI
      git branch -D "$current_branch"
    fi
    current_branch="main"
  else
    echo "Current branch '$current_branch' is not a merged PR branch; staying on '$current_branch'."
  fi
elif [[ "$current_branch" == "main" ]]; then
  if [[ -z "$dirty" ]]; then
    git pull --ff-only origin main
  else
    echo "On 'main' with uncommitted changes; skipping pull."
  fi
fi

# Prune any other local branches whose PR/upstream is merged and gone
while IFS= read -r branch; do
  [[ -z "$branch" ]] && continue
  [[ "$branch" == "main" || "$branch" == "gh-pages" || "$branch" == "$current_branch" ]] && continue
  merge_kind="$(is_branch_merged_and_done "$branch" || true)"
  if [[ -n "$merge_kind" ]]; then
    if git merge-base --is-ancestor "$branch" origin/main 2>/dev/null; then
      git branch -d "$branch"
    else
      git branch -D "$branch"
    fi
  fi
done < <(git for-each-ref --format='%(refname:short)' refs/heads/)

echo ""
echo "Current status:"
git status -sb
git branch -vv
