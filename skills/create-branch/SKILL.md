---
name: create-branch
description: Create a new Git branch in the current repository and check it out. Use when the user asks to create, start, cut or make a branch, or says "create-branch".
argument-hint: <branch-name>
---

# create-branch

Run the Git operations yourself with the bundled script. Do not hand the user commands to run.

Arguments given: $ARGUMENTS

## Input

One argument, the branch name: lowercase `a-z0-9` words joined by single hyphens (`lc-20-validate-parenthesis`). Usage: `/create-branch <branch-name>`.

Ask for it if missing; never guess. Pass it exactly as the user typed it. If it is invalid, report why and ask for a new one. Do not lowercase, hyphenate or otherwise fix it, and do not suggest running with a fixed version until the user supplies it.

## Run

With the Bash tool (Git Bash on Windows), from the current working directory, single-quoting the name. If it contains a `'`, it is invalid: reject it without running anything.

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/create_branch.sh" '<branch>'
```

The script works on the repository containing the current directory. It validates the name, checks the working tree, checks local branches and `origin` (if there is one), creates from the current HEAD, and verifies the checkout. Do not `cd` elsewhere or clone anything to make it succeed.

## Handle the exit code

Add a flag only after the user has agreed to what it does. Keep earlier flags when re-running.

| Exit | Meaning | Do this |
|---|---|---|
| 0 | Success | Report repo path, branch, base, and that nothing was pushed. |
| 2 | Invalid input | Relay the message and ask for a corrected value. |
| 3 | Current directory is not in a Git repository | Report it and ask the user to open or name the repository. |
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
