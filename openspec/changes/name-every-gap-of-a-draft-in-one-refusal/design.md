## Context

See proposal.md, Why.

## Evidence

- The forward review check already joined its own findings; the four checks read the same draft and none needs another's result.
- `verification/FR-1380` sets that a draft refused for its metric keeps its files, and the contract check may write a derived contract.

## Decisions

- **D1. With no metric line, the contract is derived in memory only.** The refusal names what the derivation lacks, and the draft's files stay.
- **D2. The proposed contract is judged only when there is one.** A missing contract is one gap, not two.
- **D3. `fixes:` holds one key per gap.** A draft with one gap gives the same list as before.

## Risks / Trade-offs

- The refusal of a poor draft is longer; it is read once.

## Forward review

### Related changes

- Several open changes add to `Approve` (`check-a-change-ready-before-it-is-approved`,
  `check-a-draft-against-the-spec-graph-before-approval`, `decide-a-batch-in-one-command`);
  none sets the order of these four checks.

### Options

Two-way door: the change can be taken back by one commit. Leaving the order and printing a hint that more checks follow would still cost a run per gap.

### Load and time budget

Four file reads in place of one to four.

### Complexity

One function of four calls.

### Resource bounds

None used.

### Recursion and re-entry

n/a: the check calls nothing that approves.

### Failure and degraded mode

A check that raises ends the run as before; nothing is written.

### Security and tenancy

No refusal is dropped; each draft refused before is refused now.

### Public interface

`fixes:` may hold more keys than refused changes.

### Observability

One friction row per gap, as `verification/FR-1106` sets.

### Second and third step

The later checks can join when a draft is seen refused twice for them.
