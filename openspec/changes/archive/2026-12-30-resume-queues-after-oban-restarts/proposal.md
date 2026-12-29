## Why

On 2026-12-07 at 05:06Z, after the root disk of `axonn-prod` filled and PostgreSQL stopped, the `Oban` child of `Lagrange.Platform` restarted. The release runs with `start_paused`, so `Lagrange.Platform.Drain.paused/1` started every queue paused, and the drain, which resumes queues only once after a release starts, never resumed them. All 31 queues stayed paused for more than an hour, until resumed by hand: no job ran, new Axonn runs stayed `admitted`, and four of them were stranded (`## Evidence` in the design; the code is `packages/lagrange_kernel/lib/lagrange/platform_drain.ex`).

## What Changes

- With `start_paused`, the drain monitors its Oban instance. When the instance restarts while the drain is neither holding nor draining, the drain resumes its queues as soon as every configured queue reports, and checks again until none is paused.

## Non-Goals

- Starting a restarted Oban unpaused: the child spec is built once, and the hold still needs paused queues when a release starts beside a sibling.
- Resuming the queues of an Oban restarted during a hold or a drain: the hold's own resume and the drain's pause stay in charge.

## Impact

- `packages/lagrange_kernel/lib/lagrange/platform_drain.ex`.
- `packages/lagrange_kernel/test/lagrange/platform_drain_test.exs`.

## Consumers

- Axonn: `ops/ansible/group_vars/all/extensions.yml` passes
  `LAGRANGE_JOBS_START_PAUSED`, which `release_env/kernel.env.j2` sets for
  every release slot, so a restarted Oban on `axonn-prod` resumes by
  itself after the pin bump.
  Cost: none; a release that never restarts Oban sees no change.
  Escape hatch: `Oban.pause_all_queues/2` still pauses the queues; the
  drain resumes only after an Oban restart.
- Reelsberry, RESHER: the same drain under the same configuration.
  Cost: none.
  Escape hatch: `start_paused: false` leaves the drain unwatched.
