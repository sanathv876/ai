#!/usr/bin/env bash
# Usage: create_branch.sh <branch> [--base <ref>] [--allow-dirty]
#                         [--checkout-local] [--track-remote]
# Works on the Git repository containing the current directory.
# Exit codes: 0 ok, 2 invalid input, 3 not in a repository, 4 git failure,
#             10 uncommitted changes, 11 branch exists locally,
#             12 branch exists only on origin, 13 operation in progress
# Never stashes, resets, cleans, forces or pushes.

export LC_ALL=C GIT_TERMINAL_PROMPT=0

die() { local code=$1; shift; printf '%s\n' "$@" >&2; exit "$code"; }

# ---- arguments -------------------------------------------------------------
[ $# -ge 1 ] || die 2 "INVALID: a branch name is required."
branch=$1; shift

base=""; allow_dirty=0; mode="create"
while [ $# -gt 0 ]; do
  case $1 in
    --base) [ -n "${2-}" ] || die 2 "INVALID: --base needs a ref."; base=$2; shift 2 ;;
    --allow-dirty) allow_dirty=1; shift ;;
    --checkout-local) mode="local"; shift ;;
    --track-remote) mode="track"; shift ;;
    *) die 2 "INVALID: unexpected argument '$1'. Give one branch name only." ;;
  esac
done

# ---- step 1: validate --------------------------------------------------------
name_re='^[a-z0-9]+(-[a-z0-9]+)*$'
if ! [[ $branch =~ $name_re ]] || [ "$branch" = "head" ] || ! git check-ref-format "refs/heads/$branch"; then
  why=()
  [ -z "$branch" ] && why+=("it is empty")
  [[ $branch =~ [A-Z] ]] && why+=("it has uppercase letters")
  [[ $branch == *_* ]] && why+=("it has underscores")
  [[ $branch =~ [[:space:]] ]] && why+=("it has spaces")
  [[ $branch == -* || $branch == *- ]] && why+=("it has a leading or trailing hyphen")
  [[ $branch == *--* ]] && why+=("it has consecutive hyphens")
  [[ $branch =~ [^A-Za-z0-9_[:space:]-] ]] && why+=("it has characters other than a-z, 0-9 and '-'")
  [ "$branch" = "head" ] && why+=("'head' is reserved")
  die 2 "INVALID BRANCH NAME: '$branch'" "Problems: $(IFS=';'; echo "${why[*]}")" \
    "Required: lowercase words of a-z/0-9 joined by single hyphens, e.g. lc-20-validate-parenthesis"
fi

# ---- step 2: current repository ----------------------------------------------
dir=$(git rev-parse --show-toplevel 2>/dev/null) \
  || die 3 "REPO: '$(pwd)' is not inside a Git working tree."
cd "$dir" || die 3 "REPO: cannot enter '$dir'."
echo "Repository: $dir"

# ---- step 3: current state --------------------------------------------------
gitdir=$(git rev-parse --git-dir) || die 3 "REPO: not a Git repository."
for f in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD BISECT_LOG rebase-merge rebase-apply; do
  [ -e "$gitdir/$f" ] && die 13 "IN PROGRESS: $f found. Finish or abort that operation first."
done

current=$(git symbolic-ref --quiet --short HEAD) || current="(detached at $(git rev-parse --short HEAD))"
echo "Current branch: $current"
status=$(git status --porcelain) || die 4 "GIT: git status failed."
if [ -n "$status" ]; then
  echo "Uncommitted changes:"; printf '%s\n' "$status"
else
  echo "Working tree: clean"
fi

# ---- step 4: does the branch exist? -----------------------------------------
# Compared case-insensitively: Windows cannot hold refs differing only in case.
local_name=$(git for-each-ref --format='%(refname:strip=2)' refs/heads | grep -ix -- "$branch" | head -n1)
remote_name=""
if git config --get remote.origin.url >/dev/null; then
  remote_refs=$(git ls-remote --heads origin) \
    || die 4 "GIT: cannot reach origin, so the remote branch check is impossible. Nothing changed."
  remote_name=$(printf '%s\n' "$remote_refs" | sed -n 's#^.*[[:space:]]refs/heads/##p' | grep -ix -- "$branch" | head -n1)
else
  echo "No 'origin' remote: checked local branches only."
fi

[ -n "$local_name" ] && [ "$local_name" != "$branch" ] \
  && die 11 "EXISTS LOCALLY with different casing: '$local_name'. Choose another name."
[ -n "$remote_name" ] && [ "$remote_name" != "$branch" ] \
  && die 12 "EXISTS ON ORIGIN with different casing: '$remote_name'. Choose another name."

case $mode in
  create)
    [ -n "$local_name" ] && die 11 "EXISTS LOCALLY: '$branch'$([ -n "$remote_name" ] && echo ' (also on origin)'). Nothing created."
    [ -n "$remote_name" ] && die 12 "EXISTS ON ORIGIN only: '$branch'. Nothing created." ;;
  local) [ -n "$local_name" ] || die 4 "GIT: no local branch '$branch' to check out." ;;
  track)
    [ -n "$local_name" ] && die 11 "EXISTS LOCALLY: '$branch'. Use --checkout-local."
    [ -n "$remote_name" ] || die 4 "GIT: no branch '$branch' on origin to track." ;;
esac

[ -n "$status" ] && [ $allow_dirty -eq 0 ] && [ "$current" != "$branch" ] \
  && die 10 "CONFIRM: uncommitted changes would come along to '$branch'. Nothing changed."

# ---- act ---------------------------------------------------------------------
case $mode in
  create)
    if [ -n "$base" ]; then
      git rev-parse --verify --quiet "$base^{commit}" >/dev/null || die 2 "INVALID: base '$base' is not a commit."
    fi
    echo "Base: ${base:-$current}"
    git switch --no-track -c "$branch" ${base:+"$base"} || die 4 "GIT: could not create '$branch'." ;;
  local)
    git switch "$branch" || die 4 "GIT: checkout refused; your changes are untouched." ;;
  track)
    git fetch origin "+refs/heads/$branch:refs/remotes/origin/$branch" || die 4 "GIT: fetch failed."
    git switch -c "$branch" --track "origin/$branch" || die 4 "GIT: checkout refused; your changes are untouched." ;;
esac

# ---- verify -------------------------------------------------------------------
now=$(git symbolic-ref --quiet --short HEAD)
[ "$now" = "$branch" ] || die 4 "VERIFY FAILED: HEAD is '${now:-detached}', expected '$branch'."
echo "SUCCESS: on branch '$now' at $(git log -1 --format='%h %s' 2>/dev/null || echo '(no commits yet)')"
