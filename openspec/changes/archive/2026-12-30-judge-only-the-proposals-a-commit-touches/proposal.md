## Why

One proposal with a bad citation blocks every commit that touches any proposal. The commit step `proposal_checks` runs when the diff holds a `proposal.md` or `design.md`, and then judges the documents of every open change (`ops/lib/gates.ex:683`): the citations check walks all of them (`packages/gatehouse_openspec/lib/gatehouse/open_spec/citations.ex:36`), and so does the forward review check.

On 2026-12-30 a commit of this session was refused for the proposal of `keep-a-seats-build-on-its-own-deps`, a change another session had landed on `main`. The commit had not touched it, and the fix belonged to that session. The operator was told of it as "stop one bad proposal from blocking everyone's commits" and answered: "Yes, do all three and merge to main".

The push check already draws this line: a finding blocks only in a change whose files the diff touches (`verification/FR-9200`).

## What Changes

- **`verification/FR-1305`**: at commit, both checks refuse only a finding of a change whose files the diff touches. The rule is the one the push check uses.

## Non-Goals

- The checks themselves, and what counts as a finding (`verification/FR-1018`, `verification/FR-1304`).
- `mix openspec.check`: it still judges every open change, so a bad proposal on `main` stays red there, for its owner.
- Reading an approved change's citation at its approval: `read-an-approved-changes-citations-at-its-approval` owns that.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: MODIFIED `verification/FR-1305`.

## Impact

- `ops`, `ops/lib/gates.ex`: the run of the step `proposal_checks`; a new module `Ops.ProposalChecks` holds it.

## Consumers

- Whoever commits a proposal or a design in this repository: a lane, a loop, an orchestrator, a person.
  Cost: a bad proposal of another change is no longer named at commit.
  Escape hatch: `mix openspec.check` names it.

## Metric

| Item | Baseline (2026-12-30) | Target |
|---|---|---|
| Open changes whose documents a commit to one proposal must keep right | all of them | 1 |
