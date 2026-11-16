# SCR-001: the `verification` row no longer brings `verification` under the cap

Status: accepted

Recommended: drop the `verification` to `spec-process` row; `split-the-coding-loop-and-verification-specs` moves a larger `spec-process` group instead, as the owner chose on 2026-11-17.

## Trigger

Signature: contradiction
Criterion: `verification/FR-071` (the one `spec_cap: 160_000`)
Iterations affected: none (planning; no task of this change has started)
Cost to date on this criterion: $0.00

## Current text

> | `verification` | `spec-process` | what is checked about the specs, locks, archive and roadmap | FR-058, FR-070 to FR-080, FR-1011, FR-1012 | 19250 | 138730 |

(proposal, What Changes table), and `spec-process` in its New Capabilities
list and `verification` in its Modified Capabilities list.

## Why the loop cannot satisfy it

The row was measured on 2026-11-14, when `verification` was 157980 bytes.
On `server/main` 1a8fabcc1 (2026-11-17) it is 180009 bytes, 20009 over the
cap. Moving the row's 19250 bytes leaves it at about 160800, still over the
cap, so the row cannot meet this change's own goal. A larger
`spec-process` group (FR-058, FR-070 to FR-080, FR-994, FR-1011, FR-1012,
FR-1031, FR-1069 to FR-1075, FR-1105, FR-1158 to FR-1160, FR-1177, FR-1178,
FR-1187, FR-1188; 46215 bytes) is drafted in
`split-the-coding-loop-and-verification-specs`, together with the split of
`coding-loop`, which is also over the cap. If both changes kept a
`spec-process` row they would move the same ids twice.

## Fault layer

Plan

The row's sizes are stale; the subject split itself is unchanged.

## Proposed replacement

> Remove the `verification` row from the What Changes table, `spec-process`
> from New Capabilities and `verification` from Modified Capabilities, and
> add one line under Non-Goals: "`verification`: moved by
> `split-the-coding-loop-and-verification-specs`, which owns the
> `spec-process` capability." Task 1.1 then names six capability names, not
> seven.

## Behavior change?

**NO**

No product or tool behaviour depends on this change's text. The outcome is
the same: `verification` is split by subject under the cap, with its ids
kept byte for byte, by the other change instead of this one. The five other
rows are unchanged.

## Blast radius

contained
Capabilities affected: verification (planning only)

## Downstream regeneration required

- [ ] contract.yaml (none: this change has no contract)
- [ ] specs/<capability>/spec.md (none: this change has no deltas yet)
- [x] proposal.md (the row and the two capability lists above)
- [x] tasks.md (task 1.1: six names instead of seven)

## Alternatives considered

- Keep the row and grow it to the 46215-byte group here. Rejected: this
  change waits on `let-the-product-word-the-shell` (its Ordering), so
  `verification` would stay over the cap until then, and `coding-loop`
  would need a second change anyway.
- Keep both rows and let whichever archives first win. Rejected: the second
  would hold REMOVED entries for ids that are already gone from
  `verification`, so its archive would fail and its deltas be rewritten.

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: one change owns the `verification` split, sized on today's spec, so no id moves twice.
