## Why

MEASURED 2026-11-14 (orchestrator, land/1114M), two gaps between a host
prepush and the commands that use it:

- **The seat checkout is not named.** `mix gatehouse.passed.import prepush
  SHA --from dev1@HOST:/home/dev1/prepush/lagrange` failed twice (land/1114M
  and once earlier) with "no row for the commit", because the run had taken
  seat 2 and wrote its pass in `/home/dev1/prepush/lagrange-2`. The seat is
  recorded only in `~/loops/logs/prepush-<sha8>.seat`, which no command
  prints. `mix gatehouse.handback` imports from the configured path the same
  way (`Gatehouse.Handback.Host`, `testing/FR-1211`), so a handback whose run
  took seat 2 records `pending-heavy` for a green run.
- **The agent CLI is not on a remote command's PATH.** A rehearsal run over
  non-interactive ssh on the loop host failed with "the agent CLI claude is
  not on PATH or gives no version": the CLI lives in `~/.local/bin`, which a
  login shell adds and a non-interactive ssh command does not. The loop's
  units set PATH themselves (`lagrange-as` leads it with `$HOME/.local/bin`);
  a script or an operator's remote command does not.

Metric: failed `passed.import` and rehearsal runs per landing for these two
causes, counted from the orchestrator's landing notes: 3 on 2026-11-14 (two
imports, one rehearsal); the change worked when it is 0 over the next ten
landings that use a seat other than 1 or a remote rehearsal.

## What Changes

- **The seat checkout is printed** (`deployment/FR-385`). `lagrange-prepush
  --wait SHORTSHA` prints `checkout: <seat clone>` when the run ends, and
  `lagrange-prepush --checkout SHORTSHA` prints the seat clone of a run,
  read from its `.seat` file.
- **The import resolves the seat** (`testing/FR-1285`). `mix
  gatehouse.passed.import GATE SHA --from-prepush SSH_TARGET` asks the host
  for the run's checkout through `lagrange-prepush --checkout` and then
  imports as `testing/FR-1111` does; the handback imports through the same
  resolution, so a run on any seat imports.
- **The rehearsal finds the agent CLI** (`coding-loop/FR-420`). When the
  agent executable is a bare name that is not on PATH, the rehearsal also
  looks in `$HOME/.local/bin`, the directory `lagrange-as` puts first; when
  it still finds none, the refusal names every directory it searched.

## Non-Goals

- Changing how seats are chosen or counted (`deployment/FR-317`).
- Changing what `passed.import` checks before it writes (`testing/FR-1111`).
- A PATH set in the shell start files of host accounts: a remote command
  that needs the loop's PATH runs through `lagrange-as`, which already sets
  it. Only the rehearsal's own lookup changes here.
- Rehearsing several changes at once, which `rehearse-each-loop-tree-once`
  covers (its `scr/001` carries the 2026-11-14 evidence on the set and the
  scratch name).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-385`.
- `testing`: adds `testing/FR-1285`.
- `coding-loop`: adds `coding-loop/FR-420`.

## Impact

- `packages/lagrange_host`: `files/lagrange-prepush` of the `loop_host` role
  and `test/loop_host_prepush_test.exs`.
- `packages/gatehouse`: `Mix.Tasks.Gatehouse.Passed.Import`,
  `Gatehouse.PassImport`, `Gatehouse.Handback.Host`, and their tests.
- `packages/lagrange_loop`: `Lagrange.Loop.Rehearsal` (the version lookup)
  and its test.
