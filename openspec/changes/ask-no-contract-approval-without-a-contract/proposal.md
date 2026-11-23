## Why

A coder of a change that has no contract asks the orchestrator to reapprove a contract that does not exist. Each ask costs an orchestrator answer and a full opus turn, and the ask can never be satisfied because there is nothing to approve. The brief that omits it is `packages/lagrange_loop/lib/lagrange/loop/handoff.ex:17` and the park that turns the ask into an item is `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2585`; see `## Evidence`.

## Evidence

- MEASURED 2026-11-22: change 217 has `skip_specs: true` and no `contract.yaml`. Its coder for gate tasks 2.2 and 4.1 asked twice for an orchestrator contract reapproval of a `contract.yaml` that does not exist and never will. An orchestrator answer and a full opus turn were spent each time.
- Read at `origin/main` `3e3ad4dfb`: the brief the coder gets (`Handoff.build/5` and `Handoff.brief/3`, `packages/lagrange_loop/lib/lagrange/loop/handoff.ex:17,66`) names the change's files, branch log, tasks and scenarios, and says nothing about whether the change has a contract. `skip_specs` is read only by `packages/gatehouse_openspec` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:179`), never by the loop. A coder's note parks the run through `park_kept/6` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2585`) with no check of what the ask asks for.

## What Changes

- **The brief says whether the change has a contract** (`coding-loop/FR-807`). The handoff states `Contract: none (skip_specs)` or `Contract: none` when the change has no `contract.yaml`, `Contract: present` otherwise, and `Resources: none` when the contract declares none.
- **A change with no contract and no resources never asks for a contract approval** (`coding-loop/FR-808`). Before a coder's ask is parked, the ask check refuses an ask for a contract approval, reapproval or amendment when the change has no contract and no resources. The run goes back to the coder with the reason `this change has no contract and no resources; there is nothing to approve`, and no orchestrator item is opened.

## Non-Goals

- Changes that have a contract: asks for their approval work as today.
- Writing a contract for change 217.
- How an approval is made (`approve-a-change-at-work-by-amendment`).

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-807` and `FR-751`, the handoff brief and the check on a coder's ask.

## Decisions

- Refuse at the ask check as well as inform in the brief: the brief prevents most asks, the check catches the rest at the cost of one short turn, not an orchestrator answer.
- Match the ask by words about a contract (`contract`, `contract.yaml`, `reapprove`, `amendment`) together with an approval verb; a block that only mentions a contract in passing is not refused.
