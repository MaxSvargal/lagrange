## Why

The host prepush of `0a76b40c` took 15 minutes of wall time on a loop host
whose budget line showed it CPU-bound, against `land3-eb06d70c3` on a quiet
host (design.md, Evidence):

| Step | `0a76b40c` | `land3` |
|---|---|---|
| `boundary.packages` | 604 s | 79 s |
| `packages compile alone` | 383 s | - |
| `sobelow` | 347 s | 93 s |
| `gettext` | 201 s | - |
| `openspec.check` | 187 s | - |
| `deps.audit` | 102 s | 9 s |
| `affected` tests | 186 s | - |

Three causes: the run started on a loaded host and shared it with loop
turns; every static step ran over every package whatever the diff touched;
and the test step was bounded by two `lagrange_host` modules
(`loop_host_prepush_test`, 87 s, and `loop_host_checkouts_test`, 69 s)
whose tests run one after another inside one module. The log gave no
per-package test totals, so finding the last cause took a second reading.
The kernel's `test.ceiling` row `sync 29` stands beside 62 sync files, so it
says nothing.

## What Changes

- **A prepush starts on a host that has room (`deployment/FR-395`).** The
  unit waits while the 5-minute load is over `PREPUSH_START_LOAD` (default:
  the core count), at most `PREPUSH_START_WAIT`, and logs the load at its
  start and its end (the verdict rows already carry the one-minute load). Loop turns already yield to a running proof
  (`coding-loop/FR-413`); this change adds no second cap.
- **`boundary.packages` and `sobelow` skip a project whose input hash
  already passed (`testing/FR-1125`).** Moved here from
  `slim-the-docker-tier` (task 12.1, now 2.0) on 2026-11-16, so the
  project hash is built in the change that uses it for four steps. A
  `runtime: false` dev and test path dependency enters the hash only
  through the files `mix.exs` evaluates from it, and `sobelow` ignores
  dependencies (SCR-001).
- **`packages compile alone` skips a package whose inputs passed
  (`testing/FR-1289`).** It joins the per-project skip
  `testing/FR-1125` gives `boundary.packages` and `sobelow`.
- **A static step whose every project passed ends at once
  (`testing/FR-1306`).** When every project of `sobelow` or every package
  of `packages compile alone` is skipped on its hash, the step starts no
  tool process and is counted with the steps passed earlier. Moved here
  from `bound-the-prepush-plan-and-stop-it-at-the-first-red` (task 6.1,
  now 2.3) on 2026-11-16.
- **A package's lanes wait only for the builds they read
  (`testing/FR-1124`).** `boundary.packages` reports each package as it
  finishes, and a suite lane waits only for its package and its path
  dependencies. Moved here from `slim-the-docker-tier` (task 11.1, now
  2.4) on 2026-11-16.
- **`gettext` and `openspec.check` run on what changed
  (`testing/FR-1290`).** `gettext` extracts only the packages whose
  inputs have no pass. The prepush runs `openspec.check` without `--all`,
  so each of its checks that declares `paths:` is reused on its content
  key (`testing/FR-1186`).
- **The prepush log names what bounded its tests (`testing/FR-1291`).**
  The test step prints one totals line per lane, with its async and sync
  modules, and ten rows of the serial ranking `testing/FR-1245` gives.
- **Split the two `lagrange_host` modules that bound the test step** by
  their `describe` blocks, so their parts run side by side (task 5.1).
- **The kernel `sync` row records the real count** (task 5.2).

## Non-Goals

- Making a ceiling fail a gate. `testing/FR-059` keeps every ceiling a
  reported finding, and a row already falls when a gate writes it.
- Making the kernel's 62 sync test files async. Their ranking comes from
  `testing/FR-1245`, and each is its own change.
- Caching `deps.audit`. Its advisory feed changes under an unchanged lock
  (design.md, D7).
- The seat count, the queue, and the run-per-branch rule
  (`run-one-prepush-per-branch-and-reattach-its-wait`).
- Slice weights between the main proof and other proofs
  (`give-the-main-proof-priority-on-a-loop-host`).

## Risks and decided questions

The kernel ceiling, the `deps.audit` cache and the seat of a waiting unit
are decided in design.md, D6 to D8.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-395`.
- `testing`: ADDED `testing/FR-1124`, `testing/FR-1125`, `testing/FR-1289`
  to `testing/FR-1291` and `testing/FR-1306`.

## Impact

- `packages/lagrange_host`: the `loop_host` role's `files/lagrange-prepush`
  and `defaults/main.yml`; `test/loop_host_prepush_test.exs` and
  `test/loop_host_checkouts_test.exs` are split. App `lagrange_host`.
- `ops/lib/gates.ex` and `ops/lib/gates/runs.ex`: the project hash and
  the skips of `boundary.packages`, `sobelow`, `packages compile alone`
  and `gettext`, the early end of a fully skipped step,
  `Ops.Gates.Runs.boundary_packages/2` (per-package report) and
  `stage_needs/2` (per-package suite edges), `openspec.check` without
  `--all`. App `ops`.
- `docs/agents/testing-runs.md`: the static skip and `mix prepush --all`.
- `packages/gatehouse`: `Gatehouse.Tests.Lanes` (totals line) and
  `Gatehouse.Tests.SerialReport` (row count). App `gatehouse`.
- `packages/lagrange_kernel/test.ceiling`: the `sync` row.

## Metric

Expected step-seconds saved on a run like `0a76b40c`, per item:

| Item | Expected saving |
|---|---|
| Start admission (`deployment/FR-395`) | up to 872 step-seconds of contention (`boundary.packages` 525, `sobelow` 254, `deps.audit` 93); the wall-time share is bounded by the critical path |
| `boundary.packages` and `sobelow` skip (`testing/FR-1125`) | ESTIMATED 70 to 85% of `boundary.packages` (43 to 373 s, on the critical path) and of `sobelow` (75 to 524 s, machine time) on a run touching one to three packages; near zero on a change to `gatehouse`, which 25 of 26 packages depend on by path |
| Early end of a fully skipped step (`testing/FR-1306`) | each of `sobelow` and `packages compile alone` under 5 s on a tree whose projects passed |
| Per-package suite edges (`testing/FR-1124`) | ESTIMATED 150 to 200 s of `affected`'s late start, on the critical path |
| `packages compile alone` skip (`testing/FR-1289`) | up to 383 s, about 90% of it when one or two packages change; with `testing/FR-1125`'s `boundary.packages` skip, up to 987 s together |
| `gettext` and `openspec.check` (`testing/FR-1290`) | up to 201 s and up to 187 s when their inputs did not change |
| Split modules (task 5.1) | up to 57 s on the test step (87 s module cut to parts of about 30 s) |
| Kernel `sync` row (task 5.2) | 0 s; the row becomes true |
| Totals in the log (`testing/FR-1291`) | one 15-minute rerun per investigation |

Target: a lane prepush that touches one package under 6 minutes of wall
time on a loop host at its normal load.
