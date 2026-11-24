# SCR-003: a guest's drill calendar is fixed, while its row may now name one

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

Recommended: task 5.5 reads the guest row's `backup_drill_calendar` and keeps its own different-weeks check, which refuses a pair of calendars that share a day.

## Trigger

Signature: contradiction
Criterion: `deployment/FR-207` (S5), task 5.5
Iterations affected: 0 (found by the drafting lane of `let-a-product-set-its-backup-retention-and-drill`)
Cost to date on this criterion: $0.00

## Current text

> The two products' drills SHALL run in different weeks.
> (`deployment/FR-207`)

> 5.5 Add a guest's drill from the restic-held dump under its own socket
> directory, render per-product calendars, and drop `cluster` from
> `<guest>-restore`; verify `deployment/FR-207/S4`, `deployment/FR-207/S5`,
> `deployment/FR-207/S11`; oracle: [...] `systemd-analyze calendar` showing
> the first and second weeks.

## Why the loop cannot satisfy it

`let-a-product-set-its-backup-retention-and-drill` (approved) adds
`deployment/FR-363`: a row of `lagrange_products` may carry
`backup_drill_calendar`, and its design says this change "should read
the guest's row calendar and keep its own check". Task 5.5 as written
fixes the owner on the first week and the guest on the second and reads
no key, so a guest row that sets `backup_drill_calendar` is ignored
silently. Read the other way, if the guest's key is honoured and the
owner's `lagrange_backup_drill_calendar` is changed to every Sunday
(RESHER's weekly drill), `FR-207`'s "different weeks" sentence cannot
hold and S5 fails. The two texts cannot both be followed.

## Fault layer

Spec - `FR-207`'s sentence and task 5.5 assume calendars no row can set.

## Proposed replacement

> `deployment/FR-207`, the sentence "The two products' drills SHALL run
> in different weeks." becomes:
>
> A guest's drill SHALL fire on its row's `backup_drill_calendar`, and on
> the second Sunday of the month at 04:00 UTC when its row sets none. The
> converge SHALL stop before any change when a guest's calendar and the
> owner's share a calendar day within a year, naming both products and
> the day.
>
> `deployment/FR-207/S5` becomes: **WHEN** the two products' drill
> calendars are rendered for the same host, **THEN** no calendar day
> holds both, and a guest row whose `backup_drill_calendar` is
> `Sun *-*-1..7 04:00:00 UTC` beside the owner's default is refused
> naming both products.
>
> Task 5.5, with the same oracle plus: a guest row that sets
> `backup_drill_calendar` renders that value in `<guest>-restore-drill`'s
> timer, and a row pair that shares a Sunday fails the converge before any
> unit is written. The check is this change's own; the owner side needs
> none, because `FR-362` already validates one calendar's grammar.

## Behavior change?

**YES**

A guest's drill day becomes settable and an overlap becomes a refusal
where it was fixed by construction. The default stays the second Sunday,
so a guest that sets nothing is unchanged. A person decides because it
adds a refusal.

## Blast radius

contained
Capabilities affected: `deployment`

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/deployment/spec.md
- [x] tasks.md (task 5.5, regenerate, do not hand-patch)
- [ ] tests for `deployment/FR-207/S5`

## Alternatives considered

Leave 5.5 as written and let `FR-363` document that a guest's key is
ignored. Rejected: a product that sets a key and sees no effect loses
trust in the knob, and the draft change's own Non-Goals promise the key
is readable from a guest's row.

Drop the overlap check once the key exists. Rejected: two scratch
clusters on one host in one night is the harm `S5` exists to prevent,
and the key makes it easier to cause.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept as recommended; let-a-product-set-its-backup-retention-and-drill (approved) still adds backup_drill_calendar to a row and task 5.5 is open, so FR-207 reads the guest row's calendar with the second Sunday as default and refuses a shared day, S5 gains the refusal, and task 5.5 its oracle.
