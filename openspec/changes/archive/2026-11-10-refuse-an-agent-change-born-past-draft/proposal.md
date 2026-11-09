## Why

On 2026-11-09 an agent lane committed a new change whose `.openspec.yaml` was added with `status: in-progress` (8957d1b9f on lane/canary-host-key). `mix precommit` and `mix openspec.check` passed. Only the orchestrator or a person approves a change, and an agent creates one as `draft`.

The agent-approval part of `Gatehouse.OpenSpec.Status.approval_findings/3` (`openspec.status.check`) fires only on `status: approved` that the base did not hold. A file born with any other status past `draft` slips through.

## What Changes

- Under `GATEHOUSE_ACTOR=agent`, a `.openspec.yaml` the diff adds, absent at the base, with any status other than `draft` is a finding. Its fix line points at `mix gatehouse.openspec.approve`.
- The refusal fix text of `status.agent_approval` says a new change is put back to `draft`.
- A person or the runner adding any status still passes. A draft to `in-progress` move by an agent still passes.

## Non-Goals

- Policing the commit-time hook: approval is checked only in `openspec.status.check`, which `precommit` and `openspec.check` run, and that stays the one place.
- Changing the diff-touched narrowing of the check.

## Impact

- `gatehouse_openspec`: `Gatehouse.OpenSpec.Status` and its test.
- `gatehouse`: the `status.agent_approval` fix text.
- Capability: `verification` (`verification/FR-1009`), requirement text unchanged.

## Consumers

- Every lane and loop session that runs `mix precommit` or `mix openspec.check` as an agent.
  Cost: an agent that wrote a non-draft status on a new change must write `draft`.
  Escape hatch: `mix gatehouse.openspec.approve` by the orchestrator or a person.
