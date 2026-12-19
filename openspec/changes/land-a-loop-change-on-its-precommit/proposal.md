## Why

See design.md, Evidence, and `packages/lagrange_loop/lib/lagrange/loop/runner.ex`. The RESHER loop converged 86 task runs in 72 hours and landed none: no
`land_queued`, no `landed` event since 2026-11-17 (gate@178, store
`lagrange_loop_gate`, 2026-12-18). Three causes, each in the platform:

- `231-let-the-system-actor-read-declared-resources` passed its finish gate at
  08:42:41Z, then `finish: [critical: ["mix gatehouse.mutate"]]` ran mutation
  testing for about an hour in front of the reviewer, the archive and the
  landing, and the run was stopped before it landed. Only precommit refuses a
  landing (`coding-loop/FR-10026`); a finish command is a check, not a gate.
- A run unit the watch starts reads `~/.config/lagrange/loop.env` only, never
  the row's env file (`~/.config/lagrange/REPO.env`, read by the watch unit's
  drop-in `20-row-env.conf`, `deployment/FR-301`). A row key such as the
  product's push switch reached the watch and no run, so every run landed with
  `push: false`.
- Runs 44b497f1 and 51650c90 were stopped by the watch after about 50 minutes
  (database timeouts, a build-directory lock wait), reaped as orphans and
  resumed by `rule:orphaned`. Each such stop spent one of the run's three
  resumes; past them the run waits on its orphan ask and every change that
  depends on it waits behind it.

## What Changes

- **Finish commands run after the landing (`coding-loop/FR-10172` added,
  `coding-loop/FR-020` modified).** The finished change goes from its finish
  gate to the reviewer, the archive and the landing; `loop: [finish:]`'s
  commands run once the change is `landed` or `land_queued`, and a red command
  is a `finish_commands` event with its findings: fix-forward work, never a
  refusal and never a repair in front of the landing.
- **A run unit reads the row's env file (`coding-loop/FR-10173` added).** The
  role's drop-in names the row's env file in `LAGRANGE_LOOP_ROW_ENV`; each unit
  the watch starts (run, answer delivery, raise) reads it after `loop.env`.
- **A stop the watch made spends no resume (`coding-loop/FR-10174` added).**
  The watch marks the `orphaned` event of a loop whose key lapsed or whose unit
  it stopped with `harness: true`; the reap carries the mark, and an answer of
  `rule:orphaned` to such a reap is not counted against `Reap.limit/0`, so the
  run is resumed in the tick that reaps it and its dependants are not held.
- **A converged task lands at once (`coding-loop/FR-10175` added).** gate@178,
  8 h to 21:30 2026-12-19: RESHER converged 10 task runs and queued no
  landing, since a run that skips a later task (a `{person}` task, a held one)
  ends `waiting` and its change's finish never starts. A converged task the
  run does not follow with another task of its change now lands through the
  land queue on the finish gate, recorded `task_landed`.
- **A landing returns a branch only on a verdict (`coding-loop/FR-10240`
  added).** Lagrange queued 4 landings in the same window and all came back:
  compile progress lines as findings, "cheap red in format" at handback, an
  archived change's `tasks.md` in a rebase conflict, and a missing
  `/usr/local/bin/lagrange-seat-fetch`. Findings are the `gatehouse: red`
  lines, the lander formats and commits before the gate, an archived
  `tasks.md` takes the base's side, and a missing host helper is an
  environment wait.
- **The converged-to-landed ratio (`coding-loop/FR-10241` added).** A
  `landing:` line in `status` and a `land_ratio` item under 0.8 over 6 h.

## Capabilities

### New Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-10172`, `coding-loop/FR-10173`,
  `coding-loop/FR-10174`, `coding-loop/FR-10175`, `coding-loop/FR-10240`,
  `coding-loop/FR-10241` added; `coding-loop/FR-020` modified (its S3).

## Impact

`lagrange_loop`: `Lagrange.Loop.Runner` (finish order), `Lagrange.Loop.Watch`
(unit env files, harness mark), `Lagrange.Loop.Reap` (resume count).
`lagrange_host`: role `loop_host`, `tasks/repo_env.yml` (one drop-in line; the
converge restarts the watch as it does for any drop-in change). A product's
`finish:` commands keep running, after the landing; a product that relied on
them to hold a landing gets their findings as events instead.
`Lagrange.Loop.LandRatio` (new), `Lagrange.Loop.Land` (archived `tasks.md`).
`gatehouse_openspec`: `Gatehouse.OpenSpec.Land.Steps` (findings, format,
archived `tasks.md`, missing helper), `Gatehouse.OpenSpec.Land` (format step).
