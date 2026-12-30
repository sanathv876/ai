#!/usr/bin/env bash
# Runs the skill script against local bare repos standing in for GitHub.
S="$(cd "$(dirname "$0")/.." && pwd)/scripts/create_branch.sh"
T=$(mktemp -d)
export HOME="$T/home"; mkdir -p "$HOME" "$T/remotes"
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="url.file:///$(cygpath -m "$T/remotes")/.insteadOf" \
       GIT_CONFIG_VALUE_0="https://github.com/sanathv876/"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

git init -q --bare -b main "$T/remotes/demo.git"
git init -q -b main "$T/seed" && cd "$T/seed" && echo a > a && git add a && git commit -qm init
git branch remote-only && git push -q "$T/remotes/demo.git" main remote-only
cd "$T"
pass=0; fail=0
check() { # expected-code label args...
  local want=$1 label=$2; shift 2
  out=$(bash "$S" "$@" 2>&1); got=$?
  if [ $got = $want ]; then pass=$((pass+1)); echo "ok   $label"
  else fail=$((fail+1)); echo "FAIL $label (want $want, got $got)"; echo "$out"; fi
}

R="$HOME/projects/demo"
check 2 "missing branch"     demo
check 2 "url instead of name" https://github.com/sanathv876/demo good-name
check 2 "dot-dot repo"       .. good-name
for n in LC-20 lc_20 "lc 20" -x x- a--b a/b head ""; do check 2 "bad name '$n'" demo "$n"; done
check 0  "clone and create"  demo create-branch
check 11 "exists locally"    demo create-branch
check 0  "checkout local"    demo main --checkout-local
check 12 "remote only"       demo remote-only
check 0  "track remote"      demo remote-only --track-remote
echo dirty >> "$R/a"
check 10 "dirty stops"       demo feature-x
[ "$(git -C "$R" branch --show-current)" = remote-only ] && echo "ok   branch unchanged after stop" || echo "FAIL branch moved"
check 0  "dirty confirmed"   demo feature-x --allow-dirty
grep -q dirty "$R/a" && echo "ok   changes preserved" || echo "FAIL changes lost"
git -C "$R" checkout -q -- a
git clone -q https://github.com/sanathv876/demo "$HOME/Documents/demo2"
check 3  "multiple clones"   demo another
check 0  "chosen clone"      demo another --dir "$HOME/Documents/demo2"
check 3  "wrong dir"         demo another --dir "$T/seed"
git init -q "$HOME/projects/taken"
check 3  "folder taken"      taken another
check 3  "clone fails"       nope another
touch "$R/.git/MERGE_HEAD"
check 13 "merge in progress" demo more --dir "$R"
echo "passed $pass, failed $fail"
