# SCR-001: a file the consumer's own test_paths name is refused

Status: accepted

Recommended: accept; replace the two sentences below in `deployment/FR-1623` and add the two scenarios.

## Trigger

Signature: spec contradicts a consumer
Criterion: `deployment/FR-1623`, `deployment/FR-1623/S3`
Iterations affected: tasks 3.2 and 3.4 of a consumer's change 56

## Current text

"Each PATH SHALL be a relative path of a `*_test.exs` file under a `test/` directory of the tree [...]; any other list
SHALL be refused with exit 2 before a seat is taken."

## Why the loop cannot satisfy it

A consumer keeps contract tests at `openspec/changes/CHANGE/contract/*_test.exs` and names that directory in the
`test_paths` of its `mix.exs`, so `mix test` runs them and the seat refuses them. Whether `test_paths` holds a path is
known only once `mix.exs` is evaluated, which happens in a seat.

## Fault layer

Spec

## Proposed replacement

"Each PATH SHALL be a relative path of a `*_test.exs` file under a `test/` directory of the tree, or under a path the
`test_paths` of the tree's `mix.exs` name, with an optional numeric `:LINE`; any other list SHALL be refused with
exit 2, before a seat is taken when the `mix.exs` sets no `test_paths`. [...] When a directory's run stops on a compile
error, the seat SHALL drop the builds of the tree's own applications and run that directory once more, name that in one
`files:` line, and report only the second run."

#### Scenario: a path of the consumer's test_paths runs
- **GIVEN** a tree whose `mix.exs` has `test_paths: ["test", "openspec/changes/c/contract"]`
- **WHEN** a files gate names `openspec/changes/c/contract/a_test.exs`, then `src/x_test.exs`
- **THEN** the first runs in the tree's root, and the second exits 2 naming the file

#### Scenario: a stale build of the seat is not the lane's red
- **GIVEN** a seat whose build of the tree's application is stale, so the first run stops on a compile error with 0 tests
- **WHEN** the files gate runs a file that passes on a clean build
- **THEN** the seat rebuilds the application once, runs the file again, says so in one line and exits 0

## Behavior change?

**YES** - a list refused before now runs when the consumer's configuration names it.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml (two scenarios)
- [ ] specs/deployment/spec.md
- [x] tests in `packages/lagrange_host/test/loop_host_lane_gate_files_test.exs`

## Alternatives considered

- A fixed list of extra directories in the gate: rejected, a package names no product and the consumer's `mix.exs` already says it.
- Move the contract files under `test/`: rejected, the change owns its contract directory.

## Decision

- By: orchestrator, under the owner's standing grant 12 of 2026-11-13 (contained Lagrange SCRs that change behaviour)
- Date: 2026-12-24
- Rationale: a consumer's own test paths are real tests, and refusing them sends a coder back to a slow full run. The blast radius is contained; the two sentences of `deployment/FR-1623` and the two scenarios change as this request says.
