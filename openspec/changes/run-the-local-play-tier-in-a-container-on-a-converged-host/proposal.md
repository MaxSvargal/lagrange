## Why

The `:local_play` tier (`ops/tiers.exs`, the `tag: :local_play` entry) runs the loop_host, hosting and model_access
plays in a scratch directory. Its probe turns it off on every host that holds the converged marker
(`LagrangeHost.Config.converged_marker/0`), which `LagrangeHost.LocalPlay` refuses on for good reason
(`deployment/FR-304`). But the lane-gate seats, the prepush and the nightly `mix test.tiers` all run on converged
loop hosts, and lanes do not run tests on the Mac. So no gate runs the tier anywhere. Each change's tasks name a
`--include local_play` Verify line, and nothing checks it.

On 2026-12-03 the orchestrator ran the whole `packages/lagrange_host` suite with `--include local_play` in a
throwaway container on 217 (`elixir:1.20.4-otp-29`, checkout mounted at `/w`, no marker):

1. Base 46282fbd4c: 1094 of 1191 tests passed, 165 invalidated by a failed `setup_all`.
2. Lane `admit-a-gate-run-by-cpu-pressure` (integration of about 50 lane commits on that base): 1141 of 1357 passed,
   207 invalidated. About 60 failures were the lanes' own and had never run. Examples:
   - `packages/lagrange_hosting/priv/ansible/roles/roles.exs:35` did not parse (a `~S(...)` sigil holding `(0|false)`).
   - New tests had no `npm` stub, so the role's agent CLI task ran the real `npm install -g`.
   - Old tests did not override new role variables.
   - `System.cmd(..., input: ...)` is not an option on Elixir 1.20.

A role change that breaks a converge on a real host reaches main this way, and the base red keeps growing unseen.

## What Changes

- `mix test.tiers` on a host with the converged marker runs each `:local_play` lane in a throwaway container instead of
  dropping it: the repository's Elixir image, the seat's checkout mounted read-write at a scratch path, its
  `deps` and `_build` reused, no marker inside, the container removed at the end. Without Docker the lane is reported as
  skipped with the reason, not passed.
- The lane gate runs the tier when the run's diff touches a tier input (`inputs:` in `ops/tiers.exs`), and the nightly
  proof runs it always. Each compares its failures against main's last tier run and blocks only on new ones, as
  `baseline-and-collisions.md` describes for the suites.
- A one-time pass brings main's own `:local_play` reds to zero or to quarantine rows with an owner and a date.

## Non-Goals

- Running plays on the converged host itself: `deployment/FR-304` stays.
- The `:topology_container` Molecule scenario, which has its own nightly lane.

## Impact

- `ops/tiers.exs` (the tier's probe and lane runner), `packages/lagrange_test_kit/lib/lagrange_test_kit/lanes.ex`,
  `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` and the prepush unit.
- `packages/lagrange_host/test/**`: main's current tier reds.
- Load: the tier adds one container run per touched lane. The lane gate admits it like any heavy step (CPU pressure
  and free memory).
