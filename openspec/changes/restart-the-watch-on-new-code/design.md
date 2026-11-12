## Context

`mix lagrange.loop watch` (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`,
`watch_ticks/3`) runs `Lagrange.Loop.Watch.tick/2` every `loop:
[interval:]` seconds (default 60) in one BEAM for as long as its OS
service runs it (`coding-loop/FR-141`, `Lagrange.Loop.ServiceUnit`). The
BEAM loads modules lazily from the checkout's `_build`. A person or a
converge that moves the base, bumps the Lagrange pin and compiles writes
new beams under the running BEAM; the next module it loads is new code
calling old code still in memory.

`Watch.launch/7` starts each loop in its own transient unit when
`systemd-run` and the user manager answer (`coding-loop/FR-262`), else
as a `Task` inside the watch's BEAM. A unit runs `mix lagrange.loop run
... --loop RUN`, has `RestartForceExitStatus=75` and
`StartLimitBurst=4` (`@restart` in `watch.ex`), and a start again
continues in the loop's worktree. The loop already exits 75 at its wait
points (`coding-loop/FR-012`: a turn slot or heavy-run slot that ran out).

The watch's own unit is the one `ServiceUnit` renders: `Restart=on-failure`,
`RestartSec=30`, no `RestartForceExitStatus`. The launchd agent has
`KeepAlive` with `SuccessfulExit` false. Both start the watch again after
any non-zero exit.

A loop that raises is caught by `Watch.guarded/5`, which records a
`crashed` event and ends the loop `failed`. `Watch.ran/3` then lists the
change in `ended`, and `decide/2` says "the watch does not start it
again". A loop whose owner is gone is recorded `orphaned` by
`Watch.orphans/3`, and `ran/3` starts its change again from its newest
branch while it has fewer than three orphanings (`coding-loop/FR-015`).

On 2026-11-12 the RESHER watch on the dev server crashed three new loops
with `UndefinedFunctionError` for `Lagrange.Loop.Git.start_point/3`
raised from `Runner.run/3`, 26 minutes after a compile it had not been
restarted for. The stack is the watch's own: the loops ran inside its
BEAM, so `guarded/5` caught the error and ended them `failed`.

## Measurements

MEASURED 2026-11-12 on the dev machine (macOS, 14 cores, load average 4.8 to
5.3), `mix run --no-start` in the Lagrange checkout with the modules of
`lagrange_loop`, `gatehouse`, `gatehouse_openspec`, `ash`,
`ash_postgres`, `ecto`, `postgrex`, `jason`, `spark` and `reactor`
loaded, 3 runs each:

| Call | Modules | Wall |
|---|---|---|
| `:code.module_status/1` over `lagrange_loop`, `gatehouse`, `gatehouse_openspec` | 382 | 81 to 85 ms |
| `:code.modified_modules/0` over every loaded module | 5026 | 0.98 to 1.01 s |
| `:crypto.hash(:sha256, File.read!("mix.lock"))` | 51 KB | 0.1 ms |

## Decisions

### D1. The identity: the lock digest and the loaded framework modules

`Lagrange.Loop.CodeIdentity.record/0` runs once per BEAM, first thing in
the `watch` and `run` commands, and keeps in `:persistent_term` the
SHA-256 of `mix.lock` and the list of loaded modules whose object file
lies under `Mix.Project.build_path/0` in an application whose `mix.lock`
entry is not `:hex` (path and git dependencies, and the checkout's own
applications). `check/1` returns `:same` or `{:changed, %{lock: {old,
new}, modified: [module]}}`, where `modified` is the modules of that set
loaded at the time of the check that `:code.module_status/1` reads
`modified`.

The lock catches a pin bump before it is compiled. The module status
catches a recompile with the same lock: a path dependency, a product
whose loop runs Lagrange from a sibling checkout, a branch switch.
`:code.module_status/1` compares the MD5 of the loaded code with the
object file on disk, so a touched but identical beam is not a change.

A module not loaded yet is left out on purpose: when every loaded module
matches the disk, a module loaded later is from the same build, so the
code in memory is coherent. Mixed code needs at least one loaded module
that differs from the disk, and that is what the check reads.

Hex packages are left out of the module scan: they change only through
`mix.lock`, which the digest covers, and scanning them costs 1 s per
tick against 85 ms (Measurements).

### D2. The watch stops before the tick and exits 75 on a stable change

`watch_ticks/3` calls `check/1` before `Watch.tick/2`. On a change it
skips the tick (no fetch, no start, no staging deploy; the staging
deploy is code too) and prints once:

    code changed: lock 3f2a91c0 -> 8e04d7b1, 14 loaded modules differ (first Lagrange.Loop.Git); restarting on the new code

It then keeps checking every interval. It exits with `exit({:shutdown,
75})` when two consecutive checks return the same `{:changed, ...}`
(the lock pair and the modified set) and no loop task it started is
alive, or when 30 minutes passed since the first check that saw the
change (`stall_minutes`' default; a coder turn still running then is
lost and resumed from its branch by D4). Two equal checks keep the watch
from restarting into a build a person is still writing: the 15:44 to
15:47 gap of the incident was a lock change ahead of its compile.

One exit per change follows from D1: the restarted BEAM records the new
identity at its start, so it reads `:same` until the disk changes again.
A `--once` watch checks once before its tick and exits 75 the same way.

### D3. Runs check at their safe points and exit 75 with no outcome

`Runner` and `PlanRun` call `check/1` before each coder turn and before
each gate check, the points where `coding-loop/FR-012` already may exit
75. On a change they record a `code_changed` event (`data`: `old`,
`new`, `at` = `turn` or `gate`), leave the task run in the state it has
and the loop row with no outcome, and `exit({:shutdown, 75})`.

- In its own unit (`coding-loop/FR-262`) the unit starts the loop again
  on the new code, from its worktree. That reuses the 75 restart
  `@restart` already sets.
- As a task in the watch's BEAM the exit ends the task only. The loop
  row keeps the watch's OS pid as owner; D2's exit ends that BEAM, and
  the next watch records the loop `orphaned` and starts it again from its
  branch (`coding-loop/FR-015`).

A loop unit's BEAM loads lazily too, so a long-running unit meets the
same mixed code as the watch; it records its own identity at its start
in the `run` command, not the watch's.

### D4. A crash on changed code is an environment failure

`Watch.guarded/5` (both the task path and `run_started/3`) rescues as
today; before recording `crashed` it classifies. An
`UndefinedFunctionError`, an `ErlangError` whose `original` is `:undef`,
or a `BadFunctionError` while `check/1` returns `{:changed, _}` is
recorded as D3's `code_changed` event with `kind: "environment"`,
`at: "crash"` and the error's first line, and ends with exit 75 and no
outcome. The same error while `check/1` returns `:same` is a real
defect and stays `crashed` and `failed`. The check is what keeps a
genuine missing function from looping forever as an environment failure.

`Watch.ran/3` counts toward the orphan limit only the orphaned loops
whose newest event before `orphaned` is not `code_changed`; the others
resume without using the limit. The `coding-loop/FR-281` hold skips a
plan run whose last event is `code_changed`.

### D5. The watch unit names the 75 restart

`ServiceUnit` adds `RestartForceExitStatus=75` to the systemd unit.
`Restart=on-failure` already restarts on 75; the line keeps the restart
if a host's override sets `Restart=no` or `on-abnormal`, and it reads
the same as the loop units' `@restart`. The launchd agent needs nothing.
The loop host role installs the unit `setup` writes, so a converge
carries the line to the server.

## Reuse record

- Exit 75 and the unit restart on it: `coding-loop/FR-012` and
  `coding-loop/FR-262`. No new exit code and no new outcome.
- Resume from the branch: `coding-loop/FR-015`'s orphan path, with one
  exemption from its count.
- `:code.module_status/1` is OTP's own comparison of loaded code with the
  object file; no digest of our own over the beams.
- The loop store's `Event` carries `code_changed`; `Loop`'s outcome set
  is unchanged.

## Enforcement

- `coding-loop/FR-310/S1` in
  `packages/lagrange_loop/test/lagrange/loop/code_identity_test.exs` over
  a real fixture module compiled into a temporary code path, loaded, and
  compiled again on disk with another body; no mock of the module
  status.
- `coding-loop/FR-310/S2` to `S5` in
  `packages/lagrange_loop/test/lagrange/loop/watch_restart_test.exs`
  through the watch loop with an `:identity` seam (a function returning
  the check's answer per call) and the existing fixture repository and
  `:start` seam of `watch_unit_test.exs`; the exit is asserted with
  `catch_exit/1`.
- `coding-loop/FR-310/S6` in `packages/lagrange_loop/test/service_unit_test.exs`.
- `coding-loop/FR-311/S1` to `S4` in
  `packages/lagrange_loop/test/lagrange/loop/code_changed_run_test.exs`
  with the recorded agent turns of the existing runner tests.
- `coding-loop/FR-311/S5` in the existing
  `packages/lagrange_loop/test/lagrange/loop/watch_orphan_test.exs`.

## Risks

- A loop unit starts at most three times (`StartLimitBurst=4`). Each
  code change spends one; three pin bumps during one loop end its unit,
  and the watch records it orphaned and resumes it by D4's exemption.
- A person who compiles while the restarted watch boots can cost a
  second restart: the new BEAM may record its identity before the
  person's compile writes. Each restart still needs a change on disk, so
  the count is bounded by the compiles.
- A real `UndefinedFunctionError` raised in the minute a pin bump lands
  is read as an environment failure once; after the restart the same
  error meets unchanged code and ends the loop `failed` (D4).

## Open Questions

None.
