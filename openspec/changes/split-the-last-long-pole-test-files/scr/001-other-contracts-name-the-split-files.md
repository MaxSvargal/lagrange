# SCR-001: other changes' contracts name the files this change splits

Status: accepted

Recommended: accept; point each row below at the part that holds its scenario, and a row whose test does not exist yet at the part named here.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: stale link
Criterion: `testing/FR-1365` ("each part SHALL be its own test file"; S2: "the original file is not in the list") against the `test:` rows of other changes' `contract.yaml` that name a file this change removes
Iterations affected: tasks 2.1 to 2.4 of this change
Cost to date on this criterion: none yet; the rows name files the tasks remove

## Current text

The rows of open changes (archived contracts are history and stay):

> `make-the-commit-the-gate`: `testing/FR-1344/S1` to `S5`, `test/gatehouse/githooks_commit_gate_test.exs`
>
> `converge-a-loop-host-in-one-command`: `deployment/FR-251/S1` to `S5`, `test/host_probe_loop_test.exs`
>
> `spread-turns-over-one-loops-accounts`: `deployment/FR-251/S1` to `S6`, `test/host_probe_loop_test.exs`
>
> `prepare-browser-tests-on-every-gate-host`: `deployment/FR-499/S1`, `S2`, `test/host_probe_loop_test.exs`
>
> `probe-a-mirror-only-row-by-its-mirror-alone`: `deployment/FR-566/S1`, `S2`, `test/host_probe_loop_test.exs` (no test yet)
>
> `restart-a-loop-unit-onto-new-code` and `stabilize-the-loop-and-main-gate`: `deployment/FR-284/S1` to `S4`, `test/loop_host_unit_restart_test.exs`
>
> `ship-a-product-gate-preset`: `testing/FR-1137/S1`, `test/mix/tasks/gatehouse_install_test.exs`
>
> `finish-the-product-gate-preset-in-axonn`: `testing/FR-1460/S1`, `S2`, and `run-lagrange-on-the-framework-preset`: `testing/FR-1368/S1`, `test/mix/tasks/gatehouse_install_test.exs` (no test yet)

## Why the loop cannot satisfy it

The tasks of this change split each file into parts and remove it, as
`testing/FR-1365` asks. A lane never edits a `contract.yaml`, and these
contracts are other changes'. Until the rows move, a contract reader that
runs the named test file (`Gatehouse.OpenSpec.AshVerify.Scenarios`) finds
no file, and a task of those changes that writes a test "in" the old file
has to pick a part.

## Fault layer

Contract

## Proposed replacement

> `testing/FR-1344/S1`, `S2`: `test/gatehouse/githooks_commit_gate_record_test.exs`;
> `S3`: `test/gatehouse/githooks_commit_gate_standing_test.exs`;
> `S4`, `S5`: `test/gatehouse/githooks_commit_gate_shadow_test.exs`
>
> `deployment/FR-251/S1` to `S3`: `test/host_probe_loop_ready_test.exs`;
> `S4` to `S6`: `test/host_probe_loop_facilities_test.exs`
>
> `deployment/FR-499/S1`, `S2` and `deployment/FR-566/S1`, `S2`: `test/host_probe_loop_items_test.exs`
>
> `deployment/FR-284/S1`, `S2`: `test/loop_host_unit_restart_moved_test.exs`;
> `S3`, `S4`: `test/loop_host_unit_restart_quiet_test.exs`
>
> `testing/FR-1137/S1`: `test/mix/tasks/gatehouse_install_phoenix_settings_test.exs`;
> `testing/FR-1460/S1`, `S2` and `testing/FR-1368/S1`: `test/mix/tasks/gatehouse_install_project_test.exs`

## Behavior change?

**NO**

Every test keeps its name, its tags and its assertions; only the file that
holds it changes.

## Blast radius

contained
Capabilities affected: testing, deployment

## Downstream regeneration required

- [ ] contract.yaml (the nine changes above)
- [ ] specs/testing/spec.md (none)
- [ ] tasks.md (those changes' open tasks that name an old file name the part above; ticked tasks' Caught-by lines stay history)
- [ ] tests (none)

## Alternatives considered

- Keep one part under the original name. Rejected: `testing/FR-1365/S2`
  says the original file is not in the list of items.
- Leave the rows. Rejected: they name files that no longer exist.

## Decision

By: orchestrator (on the owner's behalf, standing grant 13)
Date: 2026-12-03
Rationale: Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: accepted as recommended; each `test:` row of the ten open contracts points at the part that holds its scenario, by one patch per change (`lgasks-1203-<change>.patch` for make-the-commit-the-gate, converge-a-loop-host-in-one-command, spread-turns-over-one-loops-accounts, prepare-browser-tests-on-every-gate-host, probe-a-mirror-only-row-by-its-mirror-alone, restart-a-loop-unit-onto-new-code, stabilize-the-loop-and-main-gate, ship-a-product-gate-preset, finish-the-product-gate-preset-in-axonn and run-lagrange-on-the-framework-preset), and the four open tasks that named an old file name its part. Reason: the old files are gone on main, so the rows name tests that cannot run.
