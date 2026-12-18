#!/usr/bin/env bash
# Return to an up-to-date main and delete local branches whose work is merged.
#
#   utility/git_post_merge_cleanup.sh            # do it
#   utility/git_post_merge_cleanup.sh --dry-run  # only report what it would do
#
# A branch is deleted only when every one of its commits is accounted for:
#   * its remote branch is gone and its tip is in origin/main, or
#   * its PR into main is merged and the PR contained its tip. This covers
#     squash and rebase merges, and needs an authenticated GitHub CLI (gh).
# Kept: new branches, branches with commits added after the merge, branches with
# an open PR, PRs merged into a branch other than main, and branches checked out
# in another worktree. main and gh-pages are never deleted, and uncommitted
# changes are never discarded. Git prints the commit of each deleted branch;
# `git branch <name> <commit>` restores it.

set -euo pipefail

dry_run=false
case "${1:-}" in
  "") ;;
  --dry-run) dry_run=true ;;
  *) echo "Usage: $0 [--dry-run]" >&2; exit 2 ;;
esac

cd "$(git rev-parse --show-toplevel)"
git fetch --quiet --prune origin

gh_ready=true
if ! gh auth status >/dev/null 2>&1; then
  gh_ready=false
  echo "GitHub CLI is not available or not signed in; squash-merged branches are kept."
fi

in_main() { git merge-base --is-ancestor "refs/heads/$1" origin/main; }

upstream_gone() {
  [[ "$(git for-each-ref --format='%(upstream:track)' "refs/heads/$1")" == "[gone]" ]]
}

# True when a PR merged into main contained this branch's current tip.
merged_by_pr() {
  local tip head
  $gh_ready || return 1
  tip="$(git rev-parse "refs/heads/$1")"
  while IFS= read -r head; do
    [[ -n "$head" ]] || continue
    if [[ "$tip" == "$head" ]] || git merge-base --is-ancestor "$tip" "$head" 2>/dev/null; then
      return 0
    fi
  done < <(gh pr list --head "$1" --state all --json state,baseRefName,headRefOid --jq '
      if any(.[]; .state == "OPEN") then empty
      else .[] | select(.state == "MERGED" and .baseRefName == "main") | .headRefOid end' \
    2>/dev/null || true)
  return 1
}

is_done() { { upstream_gone "$1" && in_main "$1"; } || merged_by_pr "$1"; }

# -D, not -d: is_done has already checked the commits against origin/main, while
# -d checks against HEAD and refuses when the current branch lacks them.
delete_branch() {
  if $dry_run; then
    echo "Would delete branch $1 ($(git rev-parse --short "refs/heads/$1"))."
  else
    git branch -D "$1"
  fi
}

current="$(git branch --show-current)"

if [[ -n "$current" && "$current" != "main" && "$current" != "gh-pages" ]]; then
  if ! is_done "$current"; then
    echo "Branch '$current' is not merged into main; staying on it."
  elif [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
    echo "Branch '$current' is merged, but it has uncommitted changes." >&2
    echo "Commit or stash them on a new branch, then run this script again." >&2
    exit 1
  elif $dry_run; then
    echo "Would switch from '$current' to main and update main."
    delete_branch "$current"
  else
    # Untracked files stay in place; git refuses the switch if it would
    # overwrite one.
    git switch main
    git merge --ff-only origin/main
    delete_branch "$current"
    current="main"
  fi
elif [[ "$current" == "main" ]]; then
  if $dry_run; then
    echo "Would update main."
  else
    git merge --ff-only origin/main
  fi
fi

while IFS=$'\t' read -r branch worktree; do
  [[ "$branch" == "main" || "$branch" == "gh-pages" || "$branch" == "$current" ]] && continue
  is_done "$branch" || continue
  if [[ -n "$worktree" ]]; then
    echo "Branch '$branch' is merged, but it is checked out in $worktree; keeping it."
  else
    delete_branch "$branch"
  fi
done < <(git for-each-ref --format='%(refname:short)%09%(worktreepath)' refs/heads/)

echo
git status --short --branch
git branch -vv
