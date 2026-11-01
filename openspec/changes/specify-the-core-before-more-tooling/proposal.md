## Why

Specs follow what was fun to spec rather than what runs the product. `testing` and `verification` hold 206 of 660 requirements. The engine has 30 requirements, at 1,940 lines of `lib` per requirement. Web kit is at 2,870 and hosting at 1,811. `lagrange_site` (2,902 lines) and `browser` (2,119) have no ids. Billing and webhooks have 100% of their scenarios unlinked. `bytes.ceiling` flags 16 of 19 specs and blocks none.

Depends on: `state-the-public-surface` for what to specify, and the ratchet change for dated unlinked rows.

## What Changes

- **Tooling capabilities freeze.** `testing` and `verification` take no new requirement unless a change removes one, or carries a reason. A count gate holds it.
- **Spec bytes either hold or block.** A spec is at or under its row, or the gate fails. Each of the 16 flagged specs gets a real row or gets trimmed, and the three with no row get one.
- **The core gets its requirements.** The engine's, web shell's and hosting's behaviour that has no requirement gets one, residue only.
- **Billing and webhooks get linked.** Their scenarios link to tests, or leave.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: capability freeze and spec bytes.
- `engine`, `web-shell`, `hosting`, `billing`, `webhooks`: the requirements task 3 finds. Their ids are drawn at that task, and this change's delta holds only the rules that apply now.

## Impact

- `gatehouse_openspec`: the freeze gate. `gatehouse`: `spec_bytes.ex`.
- `openspec/specs/` for the named capabilities.
- Lagrange's own test suites where linking finds a gap.

## Non-Goals

- Speccing `lagrange_site` or `browser` beyond a recorded decision on each. A marketing site may need no ids.
- Rewriting `testing` or `verification`, which only freeze.
- Reaching 0 unlinked scenarios here. The dates from `give-every-ratchet-an-owner-and-an-end` drive that.
- Requirements restating Ash attributes, which the contract rules forbid.

## Consumers

- People writing Lagrange changes.
  Cost: a change adding a tooling requirement must remove one, or give a reason.
  Escape hatch: a reason on the delta, seen in review.
- Products are not affected.
