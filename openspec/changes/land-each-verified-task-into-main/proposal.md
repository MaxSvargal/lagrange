## Why

A converged task waits on its change branch until every task of its change
is done, so a long change reaches main hours after its first task was
verified, and the person using the product sees nothing of it until then
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1102`, `land_task/3`; see Evidence).

## Evidence

- gate@178, 2026-12-19: `mix lagrange.loop status` reads "landing: 0 landed
  of 14 converged in 6 h, ratio 0.0 (floor 0.8)". The converged task runs of
  RESHER changes `175-parallelize-synchronous-tests` and
  `23-build-report-engine` wait on their change branch until the change's
  last task is done.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, `land_task/3`
  (`coding-loop/FR-10175`): a converged task lands only when the run does not
  go on with another task of the same change; otherwise it waits for the
  change's finish (`coding-loop/FR-020`).
- Owner, 2026-12-19, in chat: "Да. Задачи 175, 23 и движков попадают в main
  сразу после проверки. Пользователь видит части функции раньше,
  незаконченные части прячутся за флагом." (Yes: tasks of 175, 23 and the
  engines reach main right after their check; users see parts of a feature
  earlier; unfinished parts hide behind a flag.)

## What Changes

- **Each verified task lands.** A task whose own task gate passed lands on
  the base through the existing land queue, whatever task of its change runs
  next; the run goes on from the landed head (`coding-loop/FR-10309`). This
  drops the "no later task of the change in this run" condition of
  `coding-loop/FR-10175`.
- **The change archives when its last task lands.** The finish (review,
  archive, landing) runs once, for the last task, and reviews the whole
  change from the base its first task landed on (`coding-loop/FR-10310`).
- **What stays whole-change.** A change marked `land: whole` or
  `migration: tests`, a task that touches the change's contract files, and
  the tasks a `{land: with ID}` marker groups (migrations that must land
  together) land at the change's finish or as one group
  (`coding-loop/FR-10311`).
- **One flag per change.** A product hides a change's user-visible parts
  with `Lagrange.Unfinished.shown?/1`, keyed by the change name, off in prod
  and on in test unless the product's config says otherwise
  (`platform/FR-374`).
- **No stale flag.** A precommit step finds a flag read whose change is
  archived or does not exist, so the archive's finish gate removes it
  (`gates/FR-2002`).

## Impact

`packages/lagrange_loop` (runner task landing, finish review base),
`packages/gatehouse_openspec` (metadata key `land`, task marker
`{land: with ID}`, land queue entry per task), `packages/lagrange_resource`
(`Lagrange.Unfinished`), `packages/gatehouse` (the `unfinished_flag` step),
`packages/lagrange_gen` (generated `config/test.exs` and `config/dev.exs`).
