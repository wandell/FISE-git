---
name: git-workflow
description: Manage git branches, commits, pushing, pull requests, and automatic post-merge cleanup for FISE. Use whenever preparing, committing, or pushing changes, creating branches, opening or merging pull requests on GitHub, or starting a new task after a PR has merged.
---

# FISE Git and Pull Request Workflow

## Core Principle: Never Push Directly to `main`

All commits to the codebase must enter `main` via a **pull request (PR)** on GitHub (<https://github.com/wandell/FISE-git>), never via a direct `git push origin main`. This guarantees:
- Every change is reviewed on the main site before landing.
- Automated CI (`.github/workflows/ci.yml`) validates Quarto rendering and internal link integrity before merging.
- Git history remains clean, traceable, and revertible.

## Step-by-Step Workflow

### 1. Start from an Up-to-Date `main`
Always ensure your local `main` is fresh before branching:
```bash
git checkout main
git pull origin main
```

### 2. Create a Feature Branch
Create a descriptive branch for the task:
```bash
git checkout -b <branch-name>
```
Naming conventions:
- `dev-<topic>` or `feat-<topic>` for content, chapters, figures, or feature additions (e.g., `dev-sensors-update`, `feat-wavefront-figs`)
- `fix-<topic>` for corrections, broken links, errata, or formatting fixes (e.g., `fix-bib-links`, `fix-callout-syntax`)
- `refactor-<topic>` for prose revisions, chapter re-organization, or asset restructuring

### 3. Stage and Commit Changes
Keep commits focused and coherent. Inspect changes before staging:
```bash
git status
git diff
git add <target-files>
git commit -m "type(scope): concise description"
```
Rules for commits:
- Do not commit generated build outputs (`_book/`, `.quarto/`, `.html.md` debug files) or OS cruft (`.DS_Store`).
- Verify with `git status` that only intended files are staged.

### 4. Push Feature Branch to GitHub
Push the branch and set upstream:
```bash
git push -u origin <branch-name>
```

### 5. Open a Pull Request on the Main Site
Open the PR in the browser using the GitHub CLI:
```bash
gh pr create --web
```
If running non-interactively or web opening is unavailable:
```bash
gh pr create --title "Short PR Title" --body "Summary of changes" --base main
```
Always provide the user with the direct URL to the PR on GitHub (`https://github.com/wandell/FISE-git/pull/...`) so it can be reviewed on the main site.

### 6. Review and CI Verification
- The GitHub Actions `CI` workflow (`.github/workflows/ci.yml`) automatically triggers on the PR:
  - Renders the full Quarto book.
  - Runs `utility/check_internal_links.py`.
- Review the PR diff and CI check results on GitHub before merging.

### 7. Merge on GitHub and Sync Locally (Automatic Post-Merge Cleanup)
- Complete the merge on GitHub ("the main site") or via `gh pr merge`.
- Immediately after a PR merges — **or automatically before starting a new task whenever the workspace is still on a non-`main` branch** — run the post-merge cleanup script:
```bash
utility/git_post_merge_cleanup.sh
```
Add `--dry-run` to see what it would do without changing anything.

This script safely:
1. Runs `git fetch --prune origin`.
2. Checks whether every commit on the current branch is merged: either its remote branch is gone and its tip is in `origin/main`, or a PR merged into `main` contained its tip (this covers squash merges and needs a signed-in `gh`).
3. If merged, switches to `main`, fast-forwards it to `origin/main`, and deletes the merged local branch. It stops if tracked files have uncommitted changes; untracked files stay in place.
4. Deletes other local branches that pass the same check.

It never deletes `main`, `gh-pages`, unmerged or new branches, branches with commits added after the PR merged, branches with an open PR, or branches checked out in another worktree. To restore a deleted branch, use the commit that the script printed: `git branch <name> <commit>`.

If you prefer to run the steps manually:
```bash
git fetch --prune origin
git checkout main
git pull --ff-only origin main
git branch -d <branch-name>       # delete local feature branch
```

### 8. Pre-Task Check for Agents
When starting a new task in this repository:
- If the current branch is not `main`, check whether its PR has already been merged (by running `utility/git_post_merge_cleanup.sh`).
- If it has been merged, automatically switch to `main`, pull the latest `origin/main`, and prune merged local branches before creating a fresh feature branch for the new task.
- If it has **not** been merged, stay on the branch or ask the user before switching.

## Prohibited actions
Never push to `main` (including a bare `git push` while on `main`), commit
directly to `main`, force-push `main`, or land book, chapter, or configuration
changes without a PR. Each one bypasses the review and CI described above.
