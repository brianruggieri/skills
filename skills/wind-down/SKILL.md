---
name: wind-down
description: >-
  Close out finished work: verify, commit, PR, merge when told, leave the
  checkout clean, remove what the work created, document. Use when the user says
  "wind down", "clean up behind yourself", "get us back to clean main", or
  "commit, PR, merge" at the end of a task or Run.
---

# Wind down

Each word of the user's phrase grants that step and no more: "commit, PR" stops
before merge. The git, PR and cleanup rules in `~/.claude/CLAUDE.md` and
`~/git/skills/skills/tiered-fanout/references/execution-policy.md` bind every
step. Run each step that applies, and report the ones you skipped.

## 1. Sort

`git branch --show-current`, `git status --short`, `git worktree list`, plus
the plan tail and any coordinator report. Sort every dirty path into **mine**
(this work made it) or **not mine**. Only mine gets touched.
*Done when:* every dirty path is on one list.

## 2. Verify

Re-run the gate the repo's CLAUDE.md names, every stage, including any a red
stage would skip. Compare the exit code and test-file count with what the
run reported. Grep the notes you will commit for
`api[_-]?key|secret|password|BEGIN .*PRIVATE`.
*Done when:* exit 0 and the counts agree, or you have stopped and told the user.

## 3. Commit

Stage mine by path. Two commits when the work left notes: code and tests,
then plan and review files under `.codex/`. Run `git check-ignore -v` on each
note; when an allowlist hides a file a committed note cites, add its `!` rule
in the notes commit.

## 4. PR, and merge when told

`git push -u origin <branch>`, `gh pr create --base main`. On "merge":
`gh pr checks <n>`, then `gh pr merge <n> --merge --match-head-commit <sha>`,
using the commit you verified. Message any peer session sharing the branch
first. Deploy only when the user says deploy.

## 5. Leave it clean

- **Own worktree:** copy untracked run notes to the primary checkout's
  `.codex/`, `diff -rq` the copy, then `orca worktree rm` (or
  `git worktree remove`). A worktree whose terminal Orca reports
  `retained / user_takeover` is the user's: leave it and give them the command.
- **Primary checkout:** switch it to main and `git pull --ff-only` only when
  the user asked for main ("back to clean main") and it sits on this work's
  branch with nothing dirty that is not mine. Otherwise `git fetch` and report
  where it stands.
- Delete the merged branch, local and remote; `git fetch --prune`.
- **Project extension:** if the repo has a `.claude/skills/*-wind-down/SKILL.md`
  (e.g. `myproject-wind-down`), run it here. It owns the cleanup only that
  project knows about: engine caches, editor/launcher records, generated
  evidence.

## 6. Stop what this work started

Servers, browsers, watchers, Orca terminals (`orca terminal close --terminal
<handle>`, handles from the start receipts). `orca orchestration worker-list
--terminal-state reclaimable --json` ends empty.

## 7. Document and report

Update this work's entry in the project memory (`MEMORY.md` index plus its
file): PR, merge date, what is left. Report the PR link, the gate result you
saw, what you left in place and why, and what remains.
*Done when:* main's `git status` shows only paths that were never mine, and
the report names everything you left.
