# SCR-002: the approved contract.yaml does not parse as YAML, its `scenarios:` key is missing

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

Recommended: a person commit holding only this change dir inserts the line `scenarios:` between `resources: []` and the first `  - id: deployment/FR-390/S1` of `contract.yaml`; nothing else changes.

## Trigger

Signature: contradiction
Criterion: contract.yaml
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

> resources: []
>
>   - id: deployment/FR-390/S1

## Why the loop cannot satisfy it

`Gatehouse.OpenSpec.Contract.parse/1` on this file returns `{:error,
["does not parse as YAML: Unexpected \"yamerl_collection_start\" token
following a \"yamerl_collection_end\" token"]}`. The defect is in the draft
commit 3033540d5: the list of 21 scenario rows follows `resources: []` with
no key of its own. `contract.yaml` is read-only for agents, so the lane that
landed this change could not repair it. `mix precommit` and `openspec
validate --strict` are green with it, so no gate names it today.

## Fault layer

Contract

## Proposed replacement

> resources: []
>
> scenarios:
>   - id: deployment/FR-390/S1

## Behavior change?

**NO**

The rows stay as written; only the key that holds them is added.

## Blast radius

contained
Capabilities affected: none

## Downstream regeneration required

- [ ] contract.yaml (one line)

## Alternatives considered

- Leave it. Rejected: every reader of the contract (scenario links,
  `Escalation.widened/2`, the archive) sees no scenarios.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept as recommended; the contract still lacks its scenarios: key on main 91b86aa63, the one line is added and the 20 rows stay as written (yaml parses, 20 scenarios).
