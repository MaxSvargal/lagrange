## Evidence

- RESHER loop on gate@178, 2026-12-18: 46 of 68 task verdicts in 24 h were
  `outcome: red_agent, class: lint`, findings in `.gatehouse.exs` and other
  files outside the tasks' diffs, after landings through
  `mix gatehouse.hotfix.land --skip-tests` and person commits.
- `~/manual/pin.sh` on gate@178: six hand raises of the RESHER pin.
- `packages/lagrange_kernel/lib/lagrange/product/upgrade.ex`, `include_sources/1`:
  `Igniter.include_glob/2` reads through `Rewrite.read!/2`, whose
  `Task.Supervisor.async_stream_nolink/3` gives each file the default 5 s
  and raises on the first file that fails; `run/5` read every source before
  it knew whether a step applied.
- `packages/gatehouse/lib/gatehouse/hotfix_land.ex`: the landing compiled and
  pushed with no format, credo or parse step; `--skip-tests` dropped only the
  tests step, so nothing static guarded it.

## Decisions

- One check, `Gatehouse.StaticCheck`, for every route: the parse of all
  tracked `.ex`/`.exs` files in the calling VM, then the project's own
  `compile`, `format` and `credo` gate steps through `mix gatehouse.static`,
  so a product's credo baseline is the one its gate already holds.
- The parse joins the existing `format` step: the step freeze of
  `verification/FR-1175` holds new steps.
- Attribution reads the findings' files against the task's diff from its fork
  point; a finding with no file keeps the red the agent's.

## Forward review

### Related changes

`requeue-a-gate-the-harness-failed` and `land-a-loop-change-on-its-precommit`
touch the runner and the watch; this change adds one outcome clause, one park
kind and one watch call. Lanes lgauto-1218 and lgoverflow-1218 run beside it.

### Options

Two-way door: each route's static step is one clause, removed by a revert.
Running the whole precommit on landings was rejected: minutes, not seconds.

### Load and time budget

The parse reads every tracked Elixir file once with one task per scheduler:
about 2 s for Lagrange's 6859 files on 64 cores, 11 s on 8. The steps run
whole once per landing and once per main tip.

### Complexity

One gatehouse module and task, one step in each lander, one loop module for
the main watch and attribution.

### Resource bounds

The parse holds one file per scheduler; the main watch judges each tip once
and keeps one record per repository.

### Recursion and re-entry

A red_main park resumes once main's static steps are green; a new red parks it
again with no retry spent.

### Failure and degraded mode

A static step that cannot run refuses the landing with its output; the watch
records an error and judges the tip on the next tick.

### Security and tenancy

No new input crosses a trust boundary: the check reads the repository's own
tracked files.

### Public interface

`Gatehouse.StaticCheck`, `mix gatehouse.static`, `Gatehouse.StepRun.names/1`,
exit 16 of `mix gatehouse.hotfix.land`, outcome `red_main`.

### Observability

Each landing prints `static: green` or `static: red` with every red; the
watch's tick returns `main_static` with the tip and its status.

### Second and third step

`trainq express` runs the same check on its merged tree (task 1.4).
