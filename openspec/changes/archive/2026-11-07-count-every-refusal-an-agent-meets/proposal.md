## Why

The design of `remove-the-places-agents-get-stuck` counted where agents
lost turns by reading 104 transcripts and the catch ledger by hand, a
day's work, and its estimates are upper bounds. The catch ledger
(`verification/FR-078`) records gate steps only; the refusals that cost
the most (commit hooks, `approve`, `status`, `ids`, plugin hooks, the
harness's own rules) leave no row. Without a count the next fix is a
guess, and a fix that did not work is not seen.

## What Changes

- **A friction ledger.** Each refusal of the commit hooks, `approve`,
  `status`, `ids` and the gatehouse-openspec plugin's hooks appends one
  row (time, source, refusal key, branch, head, fix line) to
  `<git-common-dir>/gatehouse/friction.tsv`, beside the catch ledger
  and in the same way: shared by every worktree, never committed
  (`verification/FR-1106`).
- **A top-causes report.** `mix gatehouse.report --friction` lists,
  over the last 7 days by default, each refusal key and failed gate
  step with its count, distinct branches, repeats on one head and fix
  line, most frequent first. `--transcripts DIR` adds the harness's own
  refusals counted from session files by a fixed pattern table
  (`verification/FR-1107`).

This change is independent of `remove-the-places-agents-get-stuck` and
should land first, so the week before those fixes is the baseline.

## Non-Goals

- Changing the catch ledger's format or `verification/FR-079`'s report.
- Storing what a refusal said beyond its key and fix line: no command
  text, no message, no path outside the repository.
- Reading transcripts by default. `--transcripts` reads only the
  directory it is given.
- The loop's own session digest and report:
  `read-a-loops-sessions-and-report`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1106` and `verification/FR-1107`.

## Impact

- `gatehouse`: `Gatehouse.Friction` (new), `Gatehouse.Report`, `mix
  gatehouse.report`, the shipped hook scripts.
- `gatehouse_openspec`: `Gatehouse.OpenSpec.Approve`,
  `Gatehouse.OpenSpec.Status`, `Gatehouse.OpenSpec.Ids`, the plugin's
  `precommit.sh`.
- Lagrange repository: `.githooks/commit-msg` and `.githooks/pre-commit`
  call the record helper; `.githooks/**` is read-only to an agent, so
  approving this change is the person's leave to edit it.
- `lagrange-orchestrator` skill: reads the report's top five when an
  orchestration starts.
