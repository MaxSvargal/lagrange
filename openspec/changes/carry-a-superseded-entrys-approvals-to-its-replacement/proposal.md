## Why

On 2026-11-26 the entry `supfix-1126` was queued and superseded its predecessor entry, which carried 7 `APPROVE` names. The new entry carried none, so the train would have landed the lane without approving those 7 changes; the orchestrator requeued `supfix-1126` by hand with the 7 names (platform ask A1 of lane asks-1127, evidence from the orchestrator's report of 2026-11-26).

`coding-loop/FR-953` of `openspec/changes/supersede-queued-ancestors-and-lift-holds-when-their-cause-lands/specs/landing/spec.md` supersedes the ancestor entries and records the new entry and the reason, and copies nothing from them. `mix gatehouse.land enqueue` takes `--approve` per entry (`openspec/changes/carry-the-train-bridges-verbs-into-the-land-queue/specs/coding-loop/spec.md:5`), so an approval that lived only on the superseded entry is lost the moment it is superseded.

## What Changes

- **Queueing carries the approvals it supersedes (`coding-loop/FR-1573`).** When `enqueue` supersedes an entry, the new entry gets the union of its own `approve` names and those of every entry it supersedes, in first-seen order, and the supersede record names the carried names. A name that main already carries as approved is dropped from the carry.
- **A request to carry nothing is explicit.** `--no-carry` queues the entry with only its own names; the record then names the names dropped, so a loss is never silent.

## Non-Goals

- Which entries are superseded: `coding-loop/FR-953`.
- Rehearsal names (`REHEARSE`): the train computes its set from the merged tree.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: `coding-loop/FR-1573` (added); it extends `coding-loop/FR-953`.

## Metric

- Superseding queues that lost an approval name: 1 on 2026-11-26 (`supfix-1126`, 7 names). Target 0.

## Impact

- `gatehouse_openspec`: `Gatehouse.OpenSpec.Land.enqueue/3` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:43`) and the entry record. The trainq bridge on the lander host reads the same entry fields; its `add` verb gets the same carry (outside this repository).
