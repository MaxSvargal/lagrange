## Context

`admit-only-ready-worktrees` made a gate run check its worktree before it takes
a seat. Its builder named three things it could not settle
(`~/orch/ready-1124.md`, "Open questions for a person"). On 2026-11-24 the owner
said "take best practices yourself", and the orchestrator took the three
decisions below. They are recorded here with that date.

## Decisions

D1. (orchestrator, 2026-11-24) A red gate run keeps its `/tmp/gl-*` directory
until the 24 hour sweep, because a red lane prints `full log at
/tmp/gl-.../x.log` and that log is the evidence; a green run's directory is
still removed at run end.
- `Gatehouse.Tests.Lanes.with_run_dir/2` takes the verdict of `fun`'s result
  (a lane run is green only when every lane passed) and removes the directory
  only for a green one. A run that raises keeps its directory too, as a red one.
- `sweep_run_dirs/2` already removes any `gl-*` older than 24 hours of this
  user, so kept directories end there; its age rule does not change.
- Cost: a red run's directory holds disk up to 24 hours. The disk floor of
  `Gatehouse.Disk` and the `reclaim` of `reclaim-the-build-caches-of-long-parked-worktrees-and-hold-new-runs-at-a-disk-floor`
  already bound it; at 1617 directories today (Evidence), a day of reds is far fewer.

D2. (orchestrator, 2026-11-24) `Warm.check/1` findings refuse a run only for
faults a run cannot pass: dangling build links, dependencies not matching
`mix.lock` after one fetch, and disk under the floor. A `:no_shared_object`
finding only warns and is counted, so loops do not park on it.
- `Ready.check/2` returns `{:ok, warnings}`; `Gate.check/4` writes one line per
  warning at the head of the run's log, `ready: warning no_shared_object DEP;
  run: mix deps.compile DEP --force`, and one counter line `ready: warnings
  no_shared_object=N`.
- The count is the grep of those lines. Measure: the number of each finding kind
  (`dangling` refusals, `no_shared_object` warnings) over the first day on 130
  after landing. The numbers readable today are in the proposal's Evidence (none
  yet, the check had printed no finding). The measurement task is `tasks.md` 4.1:
  one `grep -c` per kind over `/home/dev1/loops/_loop/gates` and
  `/tmp/lagrange-gates`, one walk. If `no_shared_object` warnings are followed by
  red gates whose log names the missing object, the next change refuses that kind.
- Why warn: the seat compiles what is missing, and a refusal costs a parked loop
  a person must unpark.

D3. (orchestrator, 2026-11-24) The escape hatch `ready: false` of
`Gate.check/4` gets a CLI flag `--skip-ready-check` on `lagrange-lane-gate` and
the gate mix task, printed in the run record whenever used.
- Finding while designing (not a decision): the check runs only inside
  `Lagrange.Loop.Gate.check/4`, in the submitting worktree. `mix gatehouse.run`
  and `mix gatehouse.remote` live in `gatehouse`, which `gatehouse_openspec`
  and `lagrange_loop` depend on, so they cannot call `Ready` or `Warm`; and the
  seat's `lagrange-lane-gate` cleans its own clone and runs `mix deps.get`
  itself (`prepare` in the entry), so a check there would find nothing the entry
  does not already fix. No entry other than `Gate.check/4` holds a check to skip.
- Best practice taken: the flag is accepted and recorded at every entry a
  person types, so a run is never silently unchecked. `mix gatehouse.run`,
  `mix gatehouse.remote` and `lagrange-lane-gate` accept `--skip-ready-check`
  and print `ready check skipped (--skip-ready-check)` in their run record.
  `Gate.check/4` passes the flag to the child it starts when `ready: false`
  was given explicitly, and writes the same line into its own log. A run with
  `:command` given (a test) skips the check by default and is not "used".
- The flag changes nothing else: seat, queue, floor and deps preparation run as
  they do now.
- Question for a person at approval: if the entries should not accept a flag
  that does nothing but record, drop FR-822 scenarios S2 and S3. The decision as
  given is built here.

## Risks

- A kept red directory can hold a large build copy. D1 keeps the whole
  directory; a later change may keep only `*.log` and remove the rest.
- A `no_shared_object` warning that is real (a NIF that cannot be built on the
  seat) now fails later, in the lane, with the same message in the log head.

## Evidence

Read 2026-11-24, in the worktree at `lane/ready-1124` tip 06c8978823:
- `packages/gatehouse/lib/gatehouse/tests/lanes.ex:500-519` and `:2429`: the
  directory is made and removed in `with_run_dir/2`; the red lane line prints
  the log path inside it.
- `lagrange@61469e52a:packages/lagrange_loop/lib/lagrange/loop/ready.ex:25-66`: `check/2` runs
  disk, deps and `build/1`; `build/1` refuses on any finding. Since `coding-loop/FR-833` the build part is `Gatehouse.OpenSpec.WorktreeReady.check/2`.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/warm.ex:15` and `:266-275`:
  finding kinds `:dangling` and `:no_shared_object`, and their description.
- `packages/lagrange_loop/lib/lagrange/loop/gate.ex:160-166`: `ready: false`
  skips and nothing is written.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:68-91`:
  the usage line and argument check refuse any other flag.
- Measured 2026-11-24 on 130: 3272 gate logs of dev1, 47 with the lock
  mismatch, 11 with the disk floor, 0 with a `dangling` or `no_shared_object`
  finding; 1617 `/tmp/gl-*` directories.
