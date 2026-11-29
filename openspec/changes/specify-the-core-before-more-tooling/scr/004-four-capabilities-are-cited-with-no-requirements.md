# SCR-004: framework code cites `agents`, `deployment`, `assets` and `api` ids that no spec holds

Status: superseded

Superseded 2026-11-24 by person (owner: apply all proposals)

Recommended: draft one adoption change per capability, each orchestrator-approvable, starting with the most cited (`agents/FR-277`, `agents/FR-250`, `agents/FR-272`).
Covers: ops/baselines/cited_ids.tsv#agents
Covers: ops/baselines/cited_ids.tsv#deployment
Covers: ops/baselines/cited_ids.tsv#assets
Covers: ops/baselines/cited_ids.tsv#api

## Trigger

Signature: repeat-gap
Criterion: `ops/baselines/cited_ids.tsv` rows `agents`, `deployment`, `assets`, `api`

## Current text

> agents 692 citations, deployment 40 (11 ids), assets 7 (`assets/FR-020`), api 8 (`api/FR-002`, `api/FR-003`, `api/FR-005`, `api/FR-008`)

## Why the loop cannot satisfy it

The code cites requirements a product repository once held; no living spec here states them, so a reader of a moduledoc finds nothing behind the id.

## Fault layer

Spec

## Proposed replacement

> Each adoption change ADDS the requirements the code implements under the cited ids, with scenarios linked to the existing tests, and lowers its `cited:` row to 0.

## Behavior change?

**NO**

The requirements describe code that runs today.

## Blast radius

coupled
Capabilities affected: agents, deployment, assets, api

## Alternatives considered

- Rewrite the citations to new ids. Rejected: ids are permanent, and products still cite these.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: superseded; pay-down-the-ratchet-rows (in progress) owns the cited rows: its design D3 adopts, re-cites or drops each unheld id, D7 and D8 list the agents, deployment, assets and api ids to adopt under the same ids, and its tasks 2.2 and 2.4 lower the rows; the rows on main still read agents 683, deployment 42, assets 7 and api 8.
Superseded-by: change pay-down-the-ratchet-rows (design D3, D7, D8; tasks 2.2, 2.4)
