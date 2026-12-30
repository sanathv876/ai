---
name: create-branch
description: Create a new Git branch in one of the github.com/sanathv876 repositories and check it out locally, cloning the repository first if needed. Use when the user asks to create, start, cut or make a branch, or says "create-branch".
argument-hint: <repo> <branch-name>
---

# create-branch

Run the Git operations yourself with the bundled script. Do not hand the user commands to run.

Arguments given: $ARGUMENTS

## Inputs

Usage: `/create-branch <repo> <branch-name>`, for example `/create-branch ai create-branch`.

1. Repository name under `https://github.com/sanathv876` (the name only, not a URL).
2. Branch name: lowercase `a-z0-9` words joined by single hyphens (`lc-20-validate-parenthesis`).

Ask for whichever is missing; never guess either. Pass both exactly as the user typed them. If one is invalid, report why and ask for a new one. Do not lowercase, hyphenate or otherwise fix it, and do not suggest running with a fixed version until the user supplies it.

## Run

With the Bash tool (Git Bash on Windows), single-quoting both values. If a value contains a `'`, it is invalid: reject it without running anything.

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/create_branch.sh" '<repo>' '<branch>'
```

The script validates, finds the local clone (the current directory first, then the usual project folders), or clones into `~/projects/<repo>` (override with `CREATE_BRANCH_WORKSPACE`), checks the working tree, checks local and origin branches, creates from the clone's current HEAD, and verifies the checkout.

## Handle the exit code

Add a flag only after the user has agreed to what it does. Keep earlier flags when re-running.

| Exit | Meaning | Do this |
|---|---|---|
| 0 | Success | Report repo path, branch, base, and that nothing was pushed. |
| 2 | Invalid input | Relay the message and ask for a corrected value. |
| 3 | Wrong, ambiguous or uncloneable repository | If several clones are listed, ask which, then add `--dir <clone>`. Otherwise report and stop. |
| 4 | Git or network failure | Report the output and stop. |
| 10 | Uncommitted changes | List them, say they will stay uncommitted and move with the user to the branch, and ask to proceed. If yes, add `--allow-dirty`. |
| 11 | Branch exists locally | Ask whether to check it out. If yes, add `--checkout-local`. |
| 12 | Branch exists only on origin | Ask whether to track and check it out. If yes, add `--track-remote`. |
| 13 | Merge, rebase, etc. in progress | Report and stop. |

For a "different casing" message under 11 or 12, ask for another name instead.

If the user asks to branch from something other than the current branch, add `--base <ref>` (for example `--base origin/main`, after `git fetch origin`).

## Rules

- Never stash, reset, clean, discard, force, delete or overwrite to get past a stop.
- Never push or commit unless the user separately asks.
- Never work around a failed check by running Git by hand.
