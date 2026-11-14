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
- **`packages compile alone` skips a package whose inputs passed
  (`testing/FR-1289`).** It joins the per-project skip
  `testing/FR-1125` gives `boundary.packages` and `sobelow`.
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
  (open question Q2).
- The seat count, the queue, and the run-per-branch rule
  (`run-one-prepush-per-branch-and-reattach-its-wait`).
- Slice weights between the main proof and other proofs
  (`give-the-main-proof-priority-on-a-loop-host`).

## Risks and decided questions

- **Q1. Enforce the kernel `sync` ceiling, or record the real count?**
  Decided by this draft: record 62. Enforcing contradicts
  `testing/FR-059`, and the falling row is already the ratchet. The change
  named in the row's tail, `run-the-serial-tests-async`, exists in no
  change or archive directory.
- **Q2. Cache `deps.audit`?** Not here. Its 93 s of excess was contention,
  which `deployment/FR-395` removes; a cache keyed by the lock and the day
  would hide an advisory published that day.
- **Q3. Does a waiting unit hold its seat?** Yes: a seat taken and then
  waited on keeps the order of `deployment/FR-386`, and a start over a busy
  host would only share the cores with the run it waits behind.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-395`.
- `testing`: ADDED `testing/FR-1289` to `testing/FR-1291`.

## Impact

- `packages/lagrange_host`: the `loop_host` role's `files/lagrange-prepush`
  and `defaults/main.yml`; `test/loop_host_prepush_test.exs` and
  `test/loop_host_checkouts_test.exs` are split. App `lagrange_host`.
- `ops/lib/gates.ex` and `ops/lib/gates/runs.ex`: the skips of
  `packages compile alone` and `gettext`, `openspec.check` without
  `--all`.
- `packages/gatehouse`: `Gatehouse.Tests.Lanes` (totals line) and
  `Gatehouse.Tests.SerialReport` (row count). App `gatehouse`.
- `packages/lagrange_kernel/test.ceiling`: the `sync` row.

## Metric

Expected step-seconds saved on a run like `0a76b40c`, per item:

| Item | Expected saving |
|---|---|
| Start admission (`deployment/FR-395`) | up to 872 step-seconds of contention (`boundary.packages` 525, `sobelow` 254, `deps.audit` 93); the wall-time share is bounded by the critical path |
| `packages compile alone` skip (`testing/FR-1289`) | up to 383 s, about 90% of it when one or two packages change; with `testing/FR-1125`'s `boundary.packages` skip, up to 987 s together |
| `gettext` and `openspec.check` (`testing/FR-1290`) | up to 201 s and up to 187 s when their inputs did not change |
| Split modules (task 5.1) | up to 57 s on the test step (87 s module cut to parts of about 30 s) |
| Kernel `sync` row (task 5.2) | 0 s; the row becomes true |
| Totals in the log (`testing/FR-1291`) | one 15-minute rerun per investigation |

Target: a lane prepush that touches one package under 6 minutes of wall
time on a loop host at its normal load.
