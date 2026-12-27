#!/usr/bin/env bash
set -euo pipefail

# Hallorama Protot — Human & AI-Friendly Collaboration CLI
# Wraps Git branches/worktrees + ./verify.sh merge gating + JSON status output.

CMD="${1:-help}"
shift || true

sanitize_name() {
  echo "$1" | tr '[:upper:] ' '[:lower:]-' | tr -cd 'a-z0-9_-'
}

has_origin() {
  git remote get-url origin >/dev/null 2>&1
}

current_branch() {
  git rev-parse --abbrev-ref HEAD
}

usage() {
  cat <<'EOF'
Hallorama Protot — Collab CLI (./collab.sh)

Usage:
  ./collab.sh start <name> [--worktree]   Create isolated branch work/<name> from main (optional separate folder)
  ./collab.sh status                      Human-readable branch, ahead/behind, and dirty files summary
  ./collab.sh json-status                 Strict JSON status for AI agents & automation scripts
  ./collab.sh save "<message>" [--wip]    Run ./verify.sh (skip with --wip), commit, and push current branch
  ./collab.sh sync                        Merge latest main into current branch and flag any conflicts
  ./collab.sh merge <name>                Gate-merge work/<name> into main (auto-aborts if ./verify.sh fails)
  ./collab.sh list                        List active work/* branches and git worktrees
  ./collab.sh done <name>                 Remove merged work/<name> branch (and worktree if present)
EOF
}

case "$CMD" in
  start)
    RAW="${1:-}"
    if [ -z "$RAW" ]; then
      echo "ERROR: provide a task/person name, e.g. ./collab.sh start alex-castle"
      exit 1
    fi
    NAME="$(sanitize_name "$RAW")"
    BRANCH="work/$NAME"
    USE_WT=false
    if [ "${2:-}" = "--worktree" ]; then
      USE_WT=true
    fi

    if has_origin; then
      git fetch origin main --quiet || true
    fi

    BASE="main"
    if git show-ref --verify --quiet refs/remotes/origin/main; then
      BASE="origin/main"
    fi

    if [ "$USE_WT" = true ]; then
      WT_DIR="../hallorama_worktrees/$NAME"
      mkdir -p ../hallorama_worktrees
      git worktree add -b "$BRANCH" "$WT_DIR" "$BASE"
      echo "Created isolated worktree: $WT_DIR (branch: $BRANCH)"
    else
      git checkout -b "$BRANCH" "$BASE"
      echo "Switched to isolated branch: $BRANCH (from $BASE)"
    fi
    ;;

  status)
    BR="$(current_branch)"
    echo "Branch: $BR"
    if git show-ref --verify --quiet refs/heads/main; then
      COUNTS="$(git rev-list --left-right --count main...HEAD)"
      echo "Behind/Ahead vs main: $COUNTS"
    fi
    echo "Changed files:"
    git status -s || true
    echo "Work branches:"
    git branch --list 'work/*' || true
    ;;

  json-status)
    BR="$(current_branch)"
    DIRTY="$(git status --porcelain | jq -R . | jq -s .)"
    BRANCHES="$( { git branch --format='%(refname:short)' | grep '^work/' || true; } | jq -R . | jq -s .)"
    CONFLICTS="$(git diff --name-only --diff-filter=U | jq -R . | jq -s .)"
    AHEAD=0
    BEHIND=0
    if git show-ref --verify --quiet refs/heads/main; then
      BEHIND="$(git rev-list --count HEAD..main)"
      AHEAD="$(git rev-list --count main..HEAD)"
    fi
    WORKTREES="$(git worktree list --porcelain | awk '/^worktree /{print $2}' | jq -R . | jq -s .)"
    jq -n \
      --arg branch "$BR" \
      --argjson ahead "$AHEAD" \
      --argjson behind "$BEHIND" \
      --argjson dirty "$DIRTY" \
      --argjson work_branches "$BRANCHES" \
      --argjson conflicts "$CONFLICTS" \
      --argjson worktrees "$WORKTREES" \
      '{current_branch:$branch, ahead_of_main:$ahead, behind_main:$behind, dirty_files:$dirty, work_branches:$work_branches, conflicts:$conflicts, worktrees:$worktrees}'
    ;;

  save)
    MSG="${1:-}"
    if [ -z "$MSG" ]; then
      echo "ERROR: provide a commit message, e.g. ./collab.sh save \"add moat bridge\""
      exit 1
    fi
    SKIP_VERIFY=false
    if [ "${2:-}" = "--wip" ]; then
      SKIP_VERIFY=true
    fi

    if [ "$SKIP_VERIFY" = false ] && [ -x "./verify.sh" ]; then
      ./verify.sh
    fi

    BR="$(current_branch)"
    git add -A
    if git diff --cached --quiet; then
      echo "No staged changes to commit on $BR."
      exit 0
    fi
    git commit -m "$MSG"
    if has_origin; then
      git push -u origin "$BR" || echo "NOTE: push failed or offline; commit is saved locally on $BR"
    fi
    echo "Saved work on $BR: $MSG"
    ;;

  sync)
    BR="$(current_branch)"
    if [ "$BR" = "main" ]; then
      if has_origin; then
        git pull --ff-only origin main
      else
        echo "On main (no origin configured)."
      fi
      exit 0
    fi
    if has_origin; then
      git fetch origin main --quiet || true
    fi
    TARGET="main"
    if git show-ref --verify --quiet refs/remotes/origin/main; then
      TARGET="origin/main"
    fi
    if ! git merge --no-edit "$TARGET"; then
      echo "CONFLICT: Resolve the files below (or ask AI using ./collab.sh json-status), then run git add <file> && git commit:"
      git diff --name-only --diff-filter=U
      exit 1
    fi
    echo "Synced $BR with latest $TARGET."
    ;;

  merge)
    RAW="${1:-}"
    if [ -z "$RAW" ]; then
      echo "ERROR: specify branch name to merge, e.g. ./collab.sh merge alex-castle"
      exit 1
    fi
    NAME="$(sanitize_name "$RAW")"
    BRANCH="work/$NAME"
    if ! git show-ref --verify --quiet "refs/heads/$BRANCH"; then
      echo "ERROR: branch '$BRANCH' does not exist locally."
      exit 1
    fi
    if ! git diff --quiet || ! git diff --cached --quiet; then
      echo "ERROR: working tree has uncommitted changes. Save or stash them first."
      exit 1
    fi

    git checkout main
    if ! git merge --no-ff --no-edit "$BRANCH"; then
      echo "CONFLICT: Merge of $BRANCH into main hit conflicts:"
      git diff --name-only --diff-filter=U
      echo "Aborting merge to keep main clean..."
      git merge --abort
      exit 1
    fi

    if [ -x "./verify.sh" ]; then
      if ! ./verify.sh; then
        echo "VERIFY FAILED: Rolling back merge commit so main stays GREEN LIGHT..."
        git reset --hard HEAD~1
        exit 1
      fi
    fi

    if has_origin; then
      git push origin main || echo "NOTE: push failed or offline; main updated locally."
    fi
    echo "MERGED: $BRANCH -> main (verified GREEN LIGHT)."
    ;;

  list)
    echo "=== Work Branches ==="
    git branch -a --list 'work/*' '*work/*' || true
    echo "=== Active Worktrees ==="
    git worktree list
    ;;

  done)
    RAW="${1:-}"
    if [ -z "$RAW" ]; then
      echo "ERROR: specify branch name to remove, e.g. ./collab.sh done alex-castle"
      exit 1
    fi
    NAME="$(sanitize_name "$RAW")"
    BRANCH="work/$NAME"
    WT_DIR="../hallorama_worktrees/$NAME"
    if [ -d "$WT_DIR" ]; then
      git worktree remove "$WT_DIR"
    fi
    git branch -d "$BRANCH"
    echo "Cleaned up $BRANCH."
    ;;

  *)
    usage
    ;;
esac
