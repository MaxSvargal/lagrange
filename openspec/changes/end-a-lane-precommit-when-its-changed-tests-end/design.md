## Context

The affected selection gives each test file a closure key (`packages/gatehouse/lib/gatehouse/tests/closure.ex`) and the lane
pool (`packages/gatehouse/lib/gatehouse/tests/lanes.ex`) splits the selected files into lanes that run together on the seat.
For a product whose router closure reaches every test the selection is the whole suite, which is correct for a train and too
slow for a lane that wants to know whether its own tests pass.

## Decisions

- **D1. The lane's own tests first, as lanes.** The lane pool already orders by duration; the changed tests are put in the lanes that start first and the verdict waits for those.
- **D2. The rest is stopped, not postponed.** A lane that ends before the whole selection must not hold its seat; the train proves the rest, as the owner ordered (translated, 2026-11-27): "Before landing ONLY the affected tests; after landing repair asynchronously."
- **D3. The record says how much ran.** A verdict with `selected_run: N/M` cannot be read as a prepush pass by the lander (`coding-loop/FR-600`).
- **D4. Opt in.** `precommit_scope: :changed` is a product setting; unset keeps today's behaviour.

## Evidence

- `~/lanes/rs11h-1127.md:4`, `:7`, `:44-46`: gate6, gate7 (`seat 6 ... ran over its wall time of 3600 s`), gate8 exit 124 with 0 FAILED lines; 501 of 501 test files selected by a `lib/resher_web` edit.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1096`: the precommit is one command to the seat wall.
- `openspec/changes/land-on-affected-tests-and-prove-main-after` on `origin/lane/affgate-1127` (`proposal.md`, `testing/FR-1583`): the train side of the same order.

## Risks / Trade-offs

- [A change breaks an unrelated test through a wide closure and is found only at the train] -> that is the owner's order; the train's red is classed and its culprit found (`eject-a-landings-culprit-by-its-failing-tests`).
- [A narrowed verdict taken for a whole one] -> D3.
