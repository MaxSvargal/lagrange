# SCR-002: cap a train at three lanes and hold a lane red alone twice

Status: accepted
Covers: openspec/changes/keep-one-train-in-flight/specs/landing/spec.md#coding-loop/FR-849
Covers: openspec/changes/keep-one-train-in-flight/specs/landing/spec.md#coding-loop/FR-850
Covers: openspec/changes/keep-one-train-in-flight/tasks.md#2.1
Covers: openspec/changes/keep-one-train-in-flight/tasks.md#2.4
Covers: openspec/changes/keep-one-train-in-flight/tasks.md#4.1

Recommended: accept, together with SCR-001; then build the cap in task 2.1 and the half order and the second alone red in SCR-001's task 2.4.

<!-- Written by the agent that detected the problem (lane landfix2-1125). -->

## Trigger

Signature: gap
Criterion: `coding-loop/FR-849` (`openspec/changes/keep-one-train-in-flight/specs/landing/spec.md:34`); `coding-loop/FR-850` (`openspec/changes/keep-one-train-in-flight/specs/landing/spec.md:53`) as SCR-001 (`openspec/changes/keep-one-train-in-flight/scr/001-split-a-red-train-in-halves-inside-the-one-flight.md`) would replace it; design D2 (`openspec/changes/keep-one-train-in-flight/design.md:100`) and its Open Question (`openspec/changes/keep-one-train-in-flight/design.md:262`); task 2.1 (`openspec/changes/keep-one-train-in-flight/tasks.md:14`); `coding-loop/FR-456` (`openspec/changes/prove-landings-in-measured-batches/specs/coding-loop/spec.md:53`)
Iterations affected: trains 28 to 36 of the stopgap, 2026-11-24 and 2026-11-25; Lagrange main has not moved since 61469e52a (2026-11-24 12:32Z)
Cost to date on this criterion: $0.00

## Current text

> It SHALL take every queued entry that is not held, oldest first, merged
> in that order onto the base in a throwaway worktree, and SHALL run one
> prepush on that merge.

Task 2.1 names the cap as a fault to catch:

> Third: take K entries only (8 in a fixture of 9); S1's nine-entry
> variant leaves one queued.

Design, Open Questions:

> D2 lets a train exceed `coding-loop/FR-457`'s K of 8. The owner's rule
> reads as "everything queued"; a person confirms or caps it when
> approving this change.

SCR-001's split proves "the first half holding the first ceil(n/2)
entries" first, and holds a one-entry red half until a new head of its
branch is enqueued.

## Why the loop cannot satisfy it

The stopgap `~/orch/trainq.sh` forms each train from every queued entry,
as `coding-loop/FR-849` says. With one train in flight, every lane that
turns green during a 1 to 3.5 hour prepush rides the next train, so the
next train is as large as the last, and one culprit lane or one load flake
reds all of it. Events in `~/orch/trainq/events.log`:

| train | formed | lanes | outcome |
|---|---|---|---|
| train28-1124 | 2026-11-24T23:44Z | 1 | red, prepush |
| train29-1125 | 2026-11-25T01:13Z | 10 | red, prepush (`sobelow`, one lane) |
| train30-1125 | 2026-11-25T03:34Z | 4 | red, `cited ids` |
| train31-1125 | 2026-11-25T04:28Z | 12 | red, prepush |
| train32-1125 | 2026-11-25T06:18Z | 7 | stopped by the orchestrator |
| train33-1125 | 2026-11-25T09:01Z | 15 | red, `bookkeeping.debt` |
| train34-1125 | 2026-11-25T11:13Z | 2 | red, `bookkeeping.debt` |
| train35-1125 | 2026-11-25T12:59Z | 21 | red, prepush (two culprit lanes, lane red35-1125) |
| train36-1125 | 2026-11-25T16:28Z | 10 | red, prepush (`split_parts_test.exs:171` and `heavy_away_test.exs:118` fail alone) |

Nine trains in 19 hours landed no lane. SCR-001's split alone does not
end this: a red train of 21 needs up to 1 + 2*ceil(log2 21) = 11 proofs of
1 to 3.5 hours each, and every lane queued meanwhile waits for the whole
split and then forms the next train of the same size. `coding-loop/FR-456`
already bounds a batch at K entries; this change's D2 lifts that bound and
leaves the cap to the person approving it. The evidence answers that open
question: a cap.

The half order matters too. Proving the larger half first spends the
longer proof on the half more likely to hold the culprit, and when it is
red, the smaller half's innocent lanes wait behind its own split. Proving
the smaller half first lands its green lanes after one short proof.

A red alone can still be a load flake (train35's `events_test.exs:90` and
`gates_budget_test.exs:48` failed only at load 121, lane red35-1125). Per
`coding-loop/FR-850` a held entry returns only with a new head, so a person
who reads the log and sees a flake has no way back for the same head. A
second red alone at the same head ends the doubt.

## Fault layer

Plan

D2 left the train size to the approval; the trains that formed under that
rule since 2026-11-24 show it never lands.

## Proposed replacement

In `coding-loop/FR-849`, replace "It SHALL take every queued entry that is
not held, oldest first, merged in that order" with:

> It SHALL take at most `land: [max_lanes:]` (default 3) entries that are
> not held: entries that name changes to approve first, then the oldest,
> and SHALL merge the ones it takes in queue order onto the base in a
> throwaway worktree. The entries it does not take SHALL stay queued with
> their queued times and SHALL form the next train.

In SCR-001's replacement of `coding-loop/FR-850`, replace "split in two
halves in queue order, the first half holding the first ceil(n/2)
entries. Each half SHALL be proved in turn" with:

> split in two halves in queue order, the first half holding the first
> floor(n/2) entries. The halves of all splits not yet proved SHALL be
> proved one at a time, the half with the fewest entries first and, on a
> tie, the one whose oldest entry was queued first; a half SHALL form
> before any queued entry and without the settle window.

and add after "is the culprit and SHALL be held with step `prepush`, the
red step and the log path":

> The hold SHALL record the branch and its head. A held culprit MAY be
> enqueued again at the same head once; an entry whose branch head was
> held alone twice SHALL NOT join a train, and SHALL be held at forming
> naming both log paths, until a new head is enqueued.

Add scenarios (ids from `mix gatehouse.openspec.id_next`):

> Scenario: a train takes three entries, approvals first
> GIVEN `land: [max_lanes: 3]`, no flight, and settled entries `a`, `b`, `c`, `d` and `e` queued in that order, `d` naming a change to approve
> WHEN the lander runs
> THEN one train forms holding `a`, `b` and `d` merged in that order, and `c` and `e` stay queued with their queued times

> Scenario: nine lanes with one culprit land eight
> GIVEN `land: [max_lanes: 3]` and nine queued entries, the sixth red at `affected` in any train that holds it
> WHEN the lander runs until the queue is empty
> THEN eight entries land, the sixth is held alone naming `affected` and its log path, and seven prepushes ran

> Scenario: a culprit red alone twice is not formed again
> GIVEN an entry held alone at head `h`, enqueued again at `h` and held alone a second time
> WHEN it is enqueued a third time at `h`
> THEN no train holds it, and it is held at forming naming both log paths

## Behavior change?

**YES**

`coding-loop/FR-849/S1` keeps its outcome (three lanes make one train); a
queue of more than `max_lanes` entries now forms several trains in turn.
Task 2.1's third fault injection becomes the rule; its replacement fault:
take every entry, and the five-entry scenario forms one train of five.

## Blast radius

coupled
Capabilities affected: landing, coding-loop

## Downstream regeneration required

- [ ] specs/landing/spec.md (`coding-loop/FR-849` text and one scenario; `coding-loop/FR-850` as SCR-001 and this SCR amend it, two scenarios)
- [ ] design.md (D2, the cap and the order; D3, the half order and the second alone red; Open Questions, the K question answered; Risks, "A bigger train is likelier red")
- [ ] tasks.md (task 2.1: the cap, `land: [max_lanes:]` read in `Gatehouse.Config`, the fault injection replaced; SCR-001's task 2.4: the half order and the second alone red, with fault injections: prove the larger half first, and the first scenario's first half holds `d`; count alone reds per branch, not per head, and a fixed head is refused; task 4.1: `max_lanes: 3` in `./.gatehouse.exs`)
- [ ] proposed/contract.yaml (the new scenario ids)
- [ ] `prove-landings-in-measured-batches`: `coding-loop/FR-456`'s K and this change's `max_lanes` are one setting (an SCR there, with SCR-001's)

## Alternatives considered

- Keep "every queued entry" and rely on SCR-001's split. Rejected: the
  split of a 21-lane train runs up to 11 proofs while the queue refills to
  the next large train (table above).
- Cap at `coding-loop/FR-457`'s K of 8. Rejected for now: trains of 7 to
  21 lanes on 2026-11-25 all went red; 3 lands a clean train in one proof
  and a one-culprit train in at most 1 + 2*ceil(log2 3) = 5. A measured K
  can replace the default later (task 4.2).
- Own the cap and the split in `land-green-lanes-in-host-trains`,
  `admit-trains-and-lane-worktrees-by-their-lock` or
  `judge-a-merge-by-the-lanes-own-changes`. Rejected: they own the
  lander's start and the `train/` intake, the lock readiness check, and
  the rehearsal scope of a merge; how a train forms and what a red train
  holds is this change's `coding-loop/FR-849` and `coding-loop/FR-850`.
- Retry every culprit once automatically. Rejected: it doubles the cost of
  a real culprit; the person who reads the held log decides the one retry.

## Evidence

The stopgap carries this rule in `~/orch/landfix2-work/trainq.sh`
(`TRAINQ_MAX_LANES`, default 3; `split/` groups, smallest first; `held/red`
and `red-alone.tsv`). Its sandbox run (`~/orch/landfix2-work/harness/run.sh`,
fake gate red on any tree holding the lane named `bad`) queued nine lanes,
one of them bad: trains of 3 (two approvals first), 3 and 3 formed; the
third went red and split 1 and 2; the 1 landed; the 2 went red and split 1
and 1; the bad lane was held alone and the last one landed: eight landed,
one held, seven proofs. Enqueued twice more at the same head, the bad lane
was red alone a second time and then not formed (`NOT-REFORMED`). Log:
`~/orch/landfix2-work/harness-run3.log`.

## Decision

By: person
Date: 2026-11-26
Rationale: accepted as recommended, together with SCR-001 (the options were this replacement, every queued entry with the split alone, a cap at K of 8, the cap in another change, and a retry of every culprit; recommended: this replacement), decided by the orchestrator under the owner's standing order of 2026-11-25, quoted: "apply the recommended option of each open question as the owner's decision". At most `land: [max_lanes:]` (default 3) entries per train, approvals first; halves proved smallest first; a head held red alone twice joins no train. This answers the design's first Open Question with a cap.
