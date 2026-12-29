# SCR-001: `verification/FR-1114` leaves another proposed file in place, and the living `verification/FR-1210` refuses it

Status: accepted

Recommended: keep `verification/FR-1210` and `FR-1211`; cut from `verification/FR-1114` what they cover, and drop its S4.

## Trigger

Signature: contradiction
Criterion: `verification/FR-1114/S4`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

> It SHALL name each other entry of the proposed folder and leave it in place.

> **GIVEN** the draft of S1 that also holds `proposed/notes.md` ... **THEN** the contract and its tests move, `proposed/notes.md` stays, and the output names it

The living `verification/FR-1210`, which landed after this change was approved:

> SHALL refuse, with the `Gatehouse.Refusal` key `approve.proposed_unmoved`, a change whose folder holds a file the approval would not move

## Why the loop cannot satisfy it

One draft with `proposed/notes.md` cannot be both approved (FR-1114/S4) and
refused (FR-1210). The second conflict is the tests folder: FR-1114 derives
it from the name of the proposed contract, and FR-1210/S2 refuses exactly
that folder while `proposed_contract_dir:` is unset. FR-1211 moves it once
the setting names it, so S1 and S3 hold on `main` with the setting.

## Fault layer

Spec

## Proposed replacement

> ### Requirement: `verification/FR-1114` - a proposed contract holds the tests it names
>
> When the `openspec: [proposed_contract:]` setting names a file, the
> approval task and the proposed contract check SHALL refuse a change,
> writing nothing for it, when a test its proposed contract names under
> `contract/` is in neither the proposed tests folder nor, for a change with
> a `contract.yaml`, its `contract/`, or when that folder is empty. The
> folder is `proposed_contract_dir:`, else the one beside the proposed
> contract with its name less the extension. The move itself is
> `verification/FR-1211`, and another file of the proposed folder is
> `verification/FR-1210`.

S1 to S3 stay, with `proposed_contract_dir: "proposed/contract"` added to the
GIVEN of S1. S4 goes, also from `contract.yaml`, and task 1.2 loses S4 and
the move by `git mv`.

## Behavior change?

**YES**

An approval with a stray proposed file stays refused, as it is today, where
this change promised to approve it and name the file.

## Blast radius

contained
Capabilities affected: verification

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/verification/spec.md
- [ ] tasks.md (1.2)

## Alternatives considered

- Build S4 and modify FR-1210 to pass a stray file with a line of output: the
  person is not stopped by a note. Rejected as the recommendation because
  FR-1210 was written after a change read approved while its contract stayed
  behind; telling a note from a forgotten contract file needs a rule nobody
  has written.

## Decision

By: orchestrator (standing permission 12: contained, Lagrange)
Date: 2026-12-29
Rationale: `verification/FR-1210` is the later rule and the safer one: a forgotten file beside a proposed contract stops the approval instead of passing with a note. S1 to S3 hold as built. The row of S4 in the approved contract, the delta text and task 1.2 are the person's step; until then S4 stays unbuilt and the change stays open.
