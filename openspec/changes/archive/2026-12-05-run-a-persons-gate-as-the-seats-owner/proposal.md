## Why

On 2026-12-01 the operator's orchestrator ran its gates on the loop host
over ssh as its own account, `slavques`. The host refused every run:
"no lane-gate-axonn.env; axonn has no lane-gate seats on this host".
The seats, their clones and their settings belong to the loop account
(`/home/loop/.config/lagrange/lane-gate-REPO.env`, read at
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:279`), and the account is in
`loopers`, which the role's sudoers lets act as `loop`. So the account
holds the right to run the gate, but the gate gives it no way to use it:
the person must log in as `loop` with a key the loop account holds.

The operator, 2026-12-01 (translated): "No, slavques must have all the
rights it needs under its own account, like bolky." Granting the person's
key to the loop account was undone the same day.

## What Changes

- **The gate hands itself over** (`deployment/FR-1937`). When the calling
  account has no `lane-gate-REPO.env` of its own and names no
  `LAGRANGE_LANE_GATE_CONF`, `lagrange-lane-gate` looks for that file in
  the other accounts' homes. For the first one whose owner the caller may
  act as without a password (`sudo -n`), it runs itself again as that
  owner, with the same arguments and stdin. A caller with no such right
  gets the refusal it gets today.

## Non-Goals

- No new right: the sudoers rule that lets `loopers` act as the loop
  account exists already and is unchanged.
- No seats per person: a person's runs take the loop account's seats and
  queue as its runs do.

## Impact

`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`
and its test `packages/lagrange_host/test/loop_host_lane_gate_handover_test.exs`.
