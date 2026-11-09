# SCR-001: contract.yaml declares a RunEvent signal pair the change cut and types the subject argument as :map

Status: accepted

## Trigger

Signature: contradiction
Criterion: resource:Lagrange.Engine.Run/action:admit_flow/argument:subject,
resource:Lagrange.Engine.RunEvent/attribute:signal_key,
resource:Lagrange.Engine.RunEvent/attribute:signal_name
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> ```yaml
>       - name: admit_flow
>         operation: modified
>         type: create
>         arguments:
>           - name: subject
>             type: :map
>             allow_nil?: true
> ```
>
> and the whole resource block:
>
> ```yaml
>   - module: Lagrange.Engine.RunEvent
>     ...
>     attributes:
>       - name: signal_name
>         operation: added
>         type: :string
>         allow_nil?: true
>       - name: signal_key
>         operation: added
>         type: :string
>         allow_nil?: true
> ```

## Why the loop cannot satisfy it

`mix gatehouse.openspec.ash_verify split-the-flow-runtime-from-agent-words
--strict` ends with three unmet criteria, which is the whole reason
`ops/scripts/archive-ready.sh` reports the change not ready (and holds
back the three changes that wait on it):

- `Run.admit_flow` argument `subject` is declared in the DSL as
  `:term` (`packages/lagrange_engine/lib/lagrange/engine/run/lifecycle.ex`),
  because the caller passes `{resource, primary_key}`, a tuple. The
  contract types it `:map`. A tuple is not a map, so `:map` cannot be
  met; the design (D3) says only that the action "gains a `subject`
  argument".
- `RunEvent.signal_name` and `RunEvent.signal_key` were the columns of gate
  signals and per-key signal delivery. Commit 4dc874690 cut gate signals,
  `engine/FR-559/S3` and `engine/FR-560` from the spec, the design and the
  tasks ("as nothing listens to them"), but not the contract rows. No such
  attribute exists in the DSL and no requirement asks for one: `FR-559`
  as it stands emits the run's transitions from `Run`, not from `RunEvent`.

Satisfying the contract as written would mean adding two dead columns and
a lossy argument type that the spec no longer asks for.

## Fault layer

Contract

## Proposed replacement

> ```yaml
>       - name: admit_flow
>         operation: modified
>         type: create
>         arguments:
>           - name: subject
>             type: :term
>             allow_nil?: true
> ```
>
> and the `Lagrange.Engine.RunEvent` resource block removed.

The exact hunks are `001-stale-resource-rows.contract.patch`; it passes
`git apply --check`.

## Behavior change?

**NO**

The shipped code and tests are unchanged. The contract now names what the
spec, the design and the code already say: the subject argument is the
tuple the runner passes, and `RunEvent` gains no attribute in this change.

## Blast radius

This change's `contract.yaml` only: one type word and one resource block.
No scenario row is touched. The change is in progress, so the corrected
contract needs `mix gatehouse.openspec.approve split-the-flow-runtime-from-agent-words
--reapprove` afterwards; the contract names no new app and no critical
resource, so the orchestrator can run it.

## Alternatives considered

Adding `signal_name` and `signal_key` to `RunEvent`: rejected, because the
owner's simplification review cut the signals that used them and nothing
reads them. Typing the argument `:map` in the code: rejected, because
`{resource, primary_key}` is a tuple and the runner, `SetSubject` and the
`engine/FR-557` tests rely on it.

## Decision

By: orchestrator
Date: 2026-11-06
Rationale: Accepted on 2026-11-06 by the orchestrator under standing permission 1
(~/.claude/standing-permissions.md): the replacement narrows the
contract to the shipped behavior; code and tests are unchanged. The
patch is applied to contract.yaml.
