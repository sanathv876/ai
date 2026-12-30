#!/usr/bin/env bash
# Usage: create_branch.sh <repo> <branch> [--dir <clone>] [--base <ref>]
#                         [--allow-dirty] [--checkout-local] [--track-remote]
# <repo> is a repository name under https://github.com/sanathv876.
# Exit codes: 0 ok, 2 invalid input, 3 repository problem, 4 git failure,
#             10 uncommitted changes, 11 branch exists locally,
#             12 branch exists only on origin, 13 operation in progress
# Never stashes, resets, cleans, forces or pushes.

export LC_ALL=C GIT_TERMINAL_PROMPT=0

OWNER="sanathv876"
WORKSPACE="${CREATE_BRANCH_WORKSPACE:-$HOME/projects}"

die() { local code=$1; shift; printf '%s\n' "$@" >&2; exit "$code"; }
lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

# ---- arguments -------------------------------------------------------------
[ $# -ge 2 ] || die 2 "INVALID: a repository name and a branch name are required."
repo=$1; branch=$2; shift 2

repo_dir=""; base=""; allow_dirty=0; mode="create"
while [ $# -gt 0 ]; do
  case $1 in
    --dir) [ -n "${2-}" ] || die 2 "INVALID: --dir needs a directory."; repo_dir=$2; shift 2 ;;
    --base) [ -n "${2-}" ] || die 2 "INVALID: --base needs a ref."; base=$2; shift 2 ;;
    --allow-dirty) allow_dirty=1; shift ;;
    --checkout-local) mode="local"; shift ;;
    --track-remote) mode="track"; shift ;;
    *) die 2 "INVALID: unexpected argument '$1'." ;;
  esac
done

# ---- step 1: validate --------------------------------------------------------
repo_re='^[A-Za-z0-9._-]+$'
if ! [[ $repo =~ $repo_re ]] || [ "$repo" = "." ] || [ "$repo" = ".." ]; then
  die 2 "INVALID REPOSITORY NAME: '$repo'" "Give only the name under https://github.com/$OWNER, e.g. ai"
fi
url="https://github.com/$OWNER/$repo"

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

# ---- step 2: locate or clone ------------------------------------------------
want=$(lower "$OWNER/$repo")

# owner/repo (lowercased) of a directory's origin, if it is on github.com
slug_of() {
  local u
  u=$(git -C "$1" config --get remote.origin.url 2>/dev/null) || return 1
  u=$(lower "$u"); u=${u%/}; u=${u%.git}
  local re='^(https://([^/@]+@)?github\.com/|git@github\.com:|ssh://git@github\.com/)(.+)$'
  [[ $u =~ $re ]] && printf '%s' "${BASH_REMATCH[3]}"
}

matches=()
add_match() {
  local top m
  top=$(git -C "$1" rev-parse --show-toplevel 2>/dev/null) || return
  [ "$(slug_of "$top")" = "$want" ] || return
  for m in "${matches[@]}"; do [ "$m" -ef "$top" ] && return; done
  matches+=("$top")
}

if [ -n "$repo_dir" ]; then
  add_match "$repo_dir"
  [ ${#matches[@]} -eq 1 ] || die 3 "REPO: '$repo_dir' is not a clone of $url."
else
  add_match "$PWD"
  if [ ${#matches[@]} -eq 0 ]; then
    roots=()
    for d in "$WORKSPACE" "$HOME/project" "$HOME/IdeaProjects" "$HOME/CLionProjects" \
             "$HOME/PycharmProjects" "$HOME/source/repos" "$HOME/Documents" \
             "$HOME/OneDrive/Documents"; do
      [ -d "$d" ] && roots+=("$d")
    done
    while IFS= read -r g; do add_match "${g%/.git}"; done < <(
      { [ ${#roots[@]} -gt 0 ] && find "${roots[@]}" -maxdepth 4 -name node_modules -prune -o -name .git -print -prune
        find "$HOME" -mindepth 2 -maxdepth 2 -name .git -print; } 2>/dev/null)
  fi
fi

if [ ${#matches[@]} -gt 1 ]; then
  die 3 "MULTIPLE CLONES of $url. Re-run with --dir <clone>, one of:" "${matches[@]}"
elif [ ${#matches[@]} -eq 1 ]; then
  dir=${matches[0]}
else
  dir="$WORKSPACE/$repo"
  [ -e "$dir" ] && die 3 "REPO: '$dir' already exists but is not a clone of $url. Not touching it."
  mkdir -p "$WORKSPACE" || die 3 "REPO: cannot create workspace '$WORKSPACE'."
  git clone "$url.git" "$dir" || die 3 "CLONE FAILED for $url."
  echo "Cloned: $dir"
fi
cd "$dir" || die 3 "REPO: cannot enter '$dir'."
echo "Repository: $(pwd)"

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
remote_refs=$(git ls-remote --heads origin) \
  || die 4 "GIT: cannot reach origin, so the remote branch check is impossible. Nothing changed."
remote_name=$(printf '%s\n' "$remote_refs" | sed -n 's#^.*[[:space:]]refs/heads/##p' | grep -ix -- "$branch" | head -n1)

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
