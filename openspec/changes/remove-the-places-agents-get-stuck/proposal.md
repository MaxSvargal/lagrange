## Why

The owner asked for coding agents that never get stuck. The design of
this change holds the measurements: 104 agent sessions of one
orchestration (2026-11-02 to 11-05, 16,637 tool calls) and the catch
ledger (2026-10-28 to 11-05, 1,789 `precommit` runs). The largest losses
are not in the gates' findings but around them:

- A third-party `PreToolUse` hook ran `mix precommit` before each of 443
  `git commit` calls (median 48 s, against 3 s for a merge) and refused
  64 commands, 29 of them not commits, most of the rest graded against
  the session's project instead of the lane's checkout. Recovery took
  about 10 tool calls each.
- 136 gate and test commands passed the 2-minute default of the shell
  tool and moved to the background; agents then polled 202 times and
  ended 17 turns "waiting" instead of finishing.
- 65 edits were refused because the file was read with `cat` or `sed`,
  not the read tool; 13 `sleep` calls were blocked.
- The `format` step failed 113 `precommit` runs (42 on format alone),
  and the `commit-msg` hook refused 30 commits (21 for body width, 10
  for subject length, 5 for a lowercase subject). Each is a mechanical
  repair the platform can make.
- 39 status lines were edited by `sed`, and `approve` refused 5
  re-approvals of an in-progress change without saying what to run.

## What Changes

- **Repair before refusing at the commit.** Gatehouse ships a git
  `pre-commit` hook that formats the staged Elixir files with no
  unstaged edits and stages them again (`verification/FR-1101`). The
  `commit-msg` hook rewraps body lines past 72 columns, capitalises the
  subject and drops its final period, and refuses only what needs
  judgment (`verification/FR-1100`).
- **Every refusal names its repair.** A refusal of the commit hooks,
  `approve`, `status` and the id check ends with a `fix:` line holding a
  command, or the doc section when no command repairs it
  (`verification/FR-1102`).
- **Re-approval of an in-progress change.** `mix
  gatehouse.openspec.approve --reapprove` approves an amended
  `in-progress` change and keeps its status (`verification/FR-1103`).
- **A session does not end on a running job.** The gatehouse-openspec
  plugin's `SubagentStop` hook blocks a subagent's turn end once while
  a background shell it started still runs
  (`verification/FR-1104`). The `lagrange-lane-protocol` skill gains the
  working rules behind the other losses: read before edit, no `sleep`,
  a 10-minute foreground timeout for gates, long output to a file, and
  stopping background tasks before the hand-back.
- **Lagrange lanes run in a Lagrange session.** Lagrange's
  `.claude/settings.json` (from `hand-back-a-lane-after-a-trial-merge`)
  turns off the third-party `elixir` plugin, whose commit hook repeats
  the gate, and the orchestrator skill starts a Lagrange orchestration
  from a Lagrange checkout. This needs an owner decision; see the
  design.

Two parts are their own changes, since they are independent:
`reserve-requirement-ids-for-each-lane` (id collisions between parallel
lanes) and `count-every-refusal-an-agent-meets` (the friction ledger and
its weekly report).

## Non-Goals

- Gate speed. `scan-the-repository-once-per-gate-run`,
  `check-boundaries-without-recompiling-every-package`,
  `cache-the-package-surface-scan-by-content` and
  `keep-a-no-op-compile-from-rewriting-the-build` own it.
- Ceilings and ratchets: `budget-the-ratchets-with-headroom` (lane
  `lane/budgets`).
- Flaky tests: `name-the-load-flakes-and-fix-them-at-their-causes`.
- Quiet gate output: `run-fewer-quieter-gates-within-a-budget`.
- The background commit gate and renumbering at the trial merge:
  `hand-back-a-lane-after-a-trial-merge`. Hooks that grade the wrong
  checkout: `keep-agent-hooks-on-their-own-checkout`.
- A commit wrapper (`mix gatehouse.commit`) or a `preflight` command.
  The design rejects both.
- Changing what any gate step finds.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1100` to `verification/FR-1104`.

## Impact

- `gatehouse`: `Gatehouse.Refusal` and `priv/refusal_fixes.tsv` (new),
  `priv/githooks/pre-commit` (new),
  `priv/githooks/commit-msg-repair` (new), `Gatehouse.Githooks`.
- `gatehouse_openspec`: `Gatehouse.OpenSpec.Approve`,
  `Gatehouse.OpenSpec.Status`, `Gatehouse.OpenSpec.Ids`,
  `priv/claude_plugin/hooks/hooks.json`,
  `priv/claude_plugin/scripts/stop-on-running-job.sh` (new), the
  `lagrange-lane-protocol` skill.
- Lagrange repository: `.githooks/commit-msg`, `.githooks/pre-commit`
  (new), `.claude/settings.json`. `.githooks/**` is read-only to an
  agent, so the approval of this change is the person's leave to edit it.
