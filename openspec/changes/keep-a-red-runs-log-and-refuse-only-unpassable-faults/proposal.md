## Why

`admit-only-ready-worktrees` (approved, built on `lane/ready-1124`) left three
gaps, which its builder recorded as open questions in `~/orch/ready-1124.md`
and the owner decided on 2026-11-24. This change closes them. It amends that
change and does not edit it.

1. A red lane prints `full log at <path>`
   (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:3019`), and the path is
   under the run's `/tmp/gl-*` directory. `with_run_dir/2` removes that
   directory when the run returns
   (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:554-562`), red or green,
   so the evidence the line names is gone when a person or an agent follows it.
2. `Lagrange.Loop.Ready.check/2` refuses the run for any finding of
   `Gatehouse.OpenSpec.Warm.check/1`
   (`lagrange@61469e52a:packages/lagrange_loop/lib/lagrange/loop/ready.ex:62-66`; since `coding-loop/FR-833` the build part is `Gatehouse.OpenSpec.WorktreeReady.check/2`). Its findings are
   of two kinds, `:dangling` and `:no_shared_object`
   (`packages/gatehouse_openspec/lib/gatehouse/open_spec/warm.ex:15`). A
   `:no_shared_object` tree can still pass its gate, because the seat compiles
   what is missing, so refusing it parks loops on a fault the run would have
   passed.
3. The escape hatch is the `ready: false` option of `Gate.check/4`
   (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:169-175`). The entries a
   person or the loop types, `mix gatehouse.run`
   (`packages/gatehouse/lib/mix/tasks/gatehouse.run.ex:30`), `mix
   gatehouse.remote`
   (`packages/gatehouse/lib/mix/tasks/gatehouse.remote.ex:26`) and
   `lagrange-lane-gate`
   (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:68`),
   take no such flag, and a run that skips the check leaves no mark in its
   record.

## Evidence

MEASURED 2026-11-24 on 130.17.17.61, read as dev2 from
`/home/dev1/loops/_loop/gates`: 3272 gate logs, 47 hold "Can't continue due to
errors on dependencies" and 11 hold "below the 1 GiB floor". None names a
`dangling` or `no_shared_object` finding, because no run had yet printed one.
`ls -d /tmp/gl-*` on that host lists 1617 directories. The count of each
finding kind over the first day is not yet readable; `tasks.md` 4.1 is its
measurement.

## What Changes

- **A red run keeps its directory.** A gate run removes its `/tmp/gl-*`
  directory at its end only when it ended green; a red run's directory stays
  until the 24 hour sweep (`coding-loop/FR-820`).
- **Only an unpassable fault refuses a run.** A dangling build link, deps that
  do not match `mix.lock` after one fetch and a disk under the floor refuse. A
  `:no_shared_object` finding is printed as a warning in the run record, counted
  by kind, and the run goes on (`coding-loop/FR-821`).
- **The escape hatch has a flag.** `--skip-ready-check` on `lagrange-lane-gate`,
  `mix gatehouse.remote` and `mix gatehouse.run`, and `Gate.check`'s `ready:
  false`, print `ready check skipped (--skip-ready-check)` in the run record
  (`coding-loop/FR-822`).

## Non-Goals

- Changing what counts as dangling or unbuilt in `Warm.check/1`.
- Keeping a green run's directory.
- Running the readiness check inside `lagrange-lane-gate` or `mix gatehouse.run`;
  see design D3.
- Editing, archiving or approving `admit-only-ready-worktrees`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-820`, `coding-loop/FR-821` and `coding-loop/FR-822`, which refine `coding-loop/FR-691` and `coding-loop/FR-692`.

## Impact

`packages/gatehouse` (run directory, two mix tasks), `packages/lagrange_loop`
(`Ready`, `Gate`), `packages/lagrange_host` (the `lagrange-lane-gate` entry).

## Consumers

- Every Lagrange loop worktree (`packages/lagrange_loop/lib/lagrange/loop/gc.ex`): a red run's log stays readable and a
  `no_shared_object` tree runs instead of parking.
  Cost: a red run's directory holds disk for up to 24 hours.
  Escape hatch: `--skip-ready-check`.
- A product's loop, such as RESHER on dev1: the same gate code
  (`packages/gatehouse/lib/gatehouse/budget.ex`), so its red runs keep their logs and its trees with unbuilt native code run.
  Cost: the same.
  Escape hatch: the same.
