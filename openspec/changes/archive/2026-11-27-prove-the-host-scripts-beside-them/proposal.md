Operator (2026-11-26): approved finishing the move leftovers, platform included, and moving the host-script checks into Lagrange.

## Why

`f1b229530` (deploy without root) broke three Axonn tests that grade
Lagrange's own `packages/lagrange_host/priv/bin/deploy.sh:2` and
`packages/lagrange_host/priv/ansible/roles/accounts/templates/cutover.sudoers.j2:8`; Axonn had to be fixed
after the fact. A change to those scripts must fail in Lagrange's own gate.
Axonn also keeps `sandbox/FR-313` (a few launches at once on one gateway),
which is Lagrange hosting behavior that `Lagrange.Hosting.Beam.Placements`
already implements and `launch_limit_test.exs` already grades without ids.

## What Changes

- `deployment/FR-1514`: a hand deploy refuses a changed tree, sends exactly
  `HEAD`, converges first when the push target has sudo, and sends nothing
  after a failed converge.
- `deployment/FR-1515`: the cutover account's sudoers holds exactly the unit
  operations as root, one pinned root scope and one entry as the build account.
- `deployment/FR-1516`: a host action runs the installed `deploy.sh`.
- `sandbox/FR-343`: gateway launches run a configured number at once
  (the behavior Axonn's `sandbox/FR-313` names; that id is taken here).
- Tests in `packages/lagrange_host/test/` and the existing
  `launch_limit_test.exs` carry the scenario ids.

Axonn's copies of these tests become redundant; removing them is Axonn's change.
