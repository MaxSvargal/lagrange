## Why

`in_place()` in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:480` names the commands that run in the caller's own tree. `gatehouse.openspec.gate_export` was not one, so a gate asked a seat for the rules of its own checkout. `gatehouse.openspec.task_commit` was not one either: on 2026-12-29 a commit of ticks and notes waited 8 minutes for a seat, to run two guards that need no compiled code.

## What Changes

- **`deployment/FR-12273`: both run in place.** `gate_export` always; `task_commit` while every staged file is Markdown or a YAML file under `openspec/`. The commit hook then runs the steps the staged files select, as in any commit.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-12273` (added), beside `deployment/FR-9364` of the draft `run-a-light-gate-locally-when-the-check-host-is-busy`.

## Non-Goals

- A commit with code: it goes to a seat as before.
- The full gate of a commit made by a person or an orchestrator, whose steps need a compiled project.

## Metric

`seat_waits_of_commits_without_code`, baseline 1 per such commit, target 0. Falsified if a `task_commit` of a `tasks.md` alone still prints a seat's refusal on a converged loop host.

## Impact

- `packages/lagrange_host`: `lagrange-mix`.
