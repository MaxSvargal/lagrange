## Context

A take is `Claims.claim/3`: `IdClaims.claim` pushes the claimant's blob, and a
`:taken` answer reads the holder and gives `:ok` for the claimant itself, a
replace under lease for a lapsed claim, else `{:taken, holder}`
(`packages/lagrange_loop/lib/lagrange/loop/claims.ex:55`). `IdClaims.replace/6`
swaps the blob only while the ref still holds the old sha
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/id_claims.ex:136`).

## Decisions

### D1. Inherit by ancestry, not by name

The holder's branch is named in the claim (`lane/gapfix-1125`). The test is
git's: the tip of `refs/heads/<holder>` on the mirror is an ancestor of the
claimant's `HEAD` (`git merge-base --is-ancestor TIP HEAD`). A branch whose
history holds all of the holder's work is its successor whatever its name. When
`coding-loop/FR-611` has recorded `head` in the claim, the test uses the later
of `head` and the mirror tip, so a holder that has not pushed its last commit is
judged by the commit its claim last named.

### D2. A fork is not a successor

When the holder has commits the claimant lacks, the two branches work in
parallel; inheriting would let both run the change. The take refuses naming
the holder and the missing count.

### D3. The take is a lease replace

Inheritance uses the same replace under lease as a lapsed claim, with the old
blob sha. Two descendants taking at once: the first replace wins; the second
reads the new holder (the first descendant), and inherits again only when its
`HEAD` contains the first descendant's tip, else it is refused as in D2. A chain
of lanes therefore passes the claim forward and a sibling never takes it.

### D4. Never a loop, a freeze or a missing branch

`loop:` claims belong to a watch on a host and lapse by their own rules;
`freeze/` claims never lapse and only a person drops them; a holder branch the
mirror lacks gives nothing to compare, so the claim stays as it is until it
lapses (`coding-loop/FR-611` ends it when the branch landed).

## Risks

- A holder that pushes after the successor inherited keeps working on a claim
  it lost. Its next refresh (`coding-loop/FR-344`) sees another holder and
  refuses, as for any lost claim.
- A successor cut from a holder's tip by mistake takes over its work: the line
  `claim inherited from H` is the trace, and `from` stays in the claim.

## Evidence

Read on 2026-11-26 from lane `gapfix2-1125` (notes under `~/orch/gapfix2-1125.md`,
not in the tree):

- `task_commit` refused the tasks of `fix-seven-loop-and-lane-gaps-found-on-1116` on
  `lane/gapfix2-1125` because the claim was held by `lane/gapfix-1125`, a lane
  claim, which counts by `lagrange@61469e52a:packages/lagrange_loop/lib/lagrange/loop/claims.ex:55`.
- `lane/gapfix2-1125` was cut from the tip of `lane/gapfix-1125`; its history
  held every commit of the holder, which stopped.
- The lane's hand commits carry `Change:` and `Task:` trailers with no claim,
  the state `coding-loop/FR-515` exists to end.
- Options put to the orchestrator: (a) re-point the claim per successor lane by
  hand; (b) a descendant of the holder inherits. The orchestrator picked (b).
