## Why

On 2026-11-17 `mix gatehouse.openspec.archive_ready` found no reason to
keep four changes open, they were archived in one commit (5691c4b1b), and
the prepush of the landing was red in `openspec.check`. Two tests named
their scenario only in the test title, with no `@tag scenario:`, and seven
requirements had no row in `openspec/specs/obligations.lock`; commit
7ae68a9fe fixed both after the fact. `archive_ready` cannot see either:
its reasons are tasks, validity, deltas, SCRs, the task ledger and the
grader (`packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_ready.ex:38`),
while the scenario-link check reads only living scenarios, which a change
joins only when it is archived. The lock write is a separate step each
archiver must remember (`packages/lagrange_loop/lib/lagrange/loop/finish.ex:74`,
`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-reviewer/references/landing.md:21`,
`ops/scripts/archive-ready.sh:373`), and the hand archive of 5691c4b1b
skipped it. See design, Evidence.

## What Changes

- **One archive command.** `mix gatehouse.openspec.archive CHANGE` runs
  `openspec archive CHANGE --yes`, then writes the obligation lock when
  `lock:` is set, as one step (`verification/FR-1301`). The loop's archive,
  the reviewer's landing reference and `ops/scripts/archive-ready.sh` call
  it instead of the two steps.
- **`archive_ready` checks the tree after the archive.** It archives the
  change with that command in a throwaway copy of the tree, runs the
  scenario-link and obligation-lock checks there, and prints as a reason
  each finding the current tree does not already have (`verification/FR-1073`,
  modified).

## Non-Goals

- Running the whole `openspec.check` before an archive; the two checks
  are the ones an archive changes the answer of.
- Archiving for the archiver; `archive_ready` still writes nothing in the
  working tree.
- Changing what the scenario-link or lock checks accept.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1073` (modified) and
  `verification/FR-1301` (added).

## Metric

- Archive commits followed by a red `openspec.check` on the same landing:
  1 on 2026-11-17 (5691c4b1b, four changes); target 0, falsified by an
  archive commit after which the prepush's `openspec.check` reports a
  scenario-link or lock finding for a requirement the archive moved
  (`verification/FR-1073/S4`).

## Impact

- gatehouse_openspec: `Gatehouse.OpenSpec.ArchiveReady`, a new
  `mix gatehouse.openspec.archive` task, the reviewer skill's
  `references/landing.md`.
- lagrange_loop: `Lagrange.Loop.Finish.archive/3` calls the shared
  archive.
- ops: `ops/scripts/archive-ready.sh` calls the shared archive.
