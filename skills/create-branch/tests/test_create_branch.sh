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
git clone -q https://github.com/sanathv876/demo "$T/demo"
R="$T/demo"; cd "$R"
pass=0; fail=0
check() { # expected-code label args...
  local want=$1 label=$2; shift 2
  out=$(bash "$S" "$@" 2>&1); got=$?
  if [ $got = $want ]; then pass=$((pass+1)); echo "ok   $label"
  else fail=$((fail+1)); echo "FAIL $label (want $want, got $got)"; echo "$out"; fi
}

check 2 "missing name"
check 2 "two arguments"     https://github.com/sanathv876/demo good-name
for n in LC-20 lc_20 "lc 20" -x x- a--b a/b head ""; do check 2 "bad name '$n'" "$n"; done
check 0  "create"           lc-20-validate-parenthesis
check 11 "exists locally"   lc-20-validate-parenthesis
check 0  "checkout local"   main --checkout-local
check 12 "remote only"      remote-only
check 0  "track remote"     remote-only --track-remote
echo dirty >> a
check 10 "dirty stops"      feature-x
[ "$(git branch --show-current)" = remote-only ] && echo "ok   branch unchanged after stop" || echo "FAIL branch moved"
check 0  "dirty confirmed"  feature-x --allow-dirty
grep -q dirty a && echo "ok   changes preserved" || echo "FAIL changes lost"
git checkout -q -- a
mkdir sub && cd sub
check 0  "from subfolder"   from-sub
touch "$R/.git/MERGE_HEAD"
check 13 "merge in progress" another
rm "$R/.git/MERGE_HEAD"
git remote set-url origin "$T/missing"
check 4  "origin unreachable" another
git remote remove origin
check 0  "no origin"        local-only
git init -q "$T/empty" && cd "$T/empty"
check 0  "repo with no commits" first
cd "$T"
check 3  "not a repo"       another
echo "passed $pass, failed $fail"
