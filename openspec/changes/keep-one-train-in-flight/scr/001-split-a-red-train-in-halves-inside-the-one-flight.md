# SCR-001: split a red train in halves inside the one flight

Status: accepted
Covers: openspec/changes/keep-one-train-in-flight/specs/landing/spec.md#coding-loop/FR-850
Covers: openspec/changes/keep-one-train-in-flight/tasks.md#2.4

Recommended: accept; then build the split as a new task 2.4 of this change, in `gatehouse_openspec`, replacing the red-train hold of task 2.2.

<!-- Written by the agent that detected the problem (lane trainbisect-1125). -->

## Trigger

Signature: gap
Criterion: `coding-loop/FR-850` (`openspec/changes/keep-one-train-in-flight/specs/landing/spec.md:51`); design D3, "Red train" (`openspec/changes/keep-one-train-in-flight/design.md:125`); task 2.2 (`openspec/changes/keep-one-train-in-flight/tasks.md:17`); Non-Goals (`openspec/changes/keep-one-train-in-flight/proposal.md:134`, `openspec/changes/keep-one-train-in-flight/proposal.md:149`)
Iterations affected: 5 red trains of the stopgap, 2026-11-24 and 2026-11-25 (train24-1124, train27-1124, train28-1124, train29-1125, train31-1125)
Cost to date on this criterion: $0.00

## Current text

> A red train SHALL hold each of its entries with step `prepush`, the red
> step and the log path, until `coding-loop/FR-456` is built, after which
> its bisection SHALL decide which entries are held.

> The batch proof, bisection and the cheap tier themselves
> (`coding-loop/FR-454` to `FR-459`): this change bounds how many trains
> fly and when one forms; the proof is theirs.

> Which reds are the host's and not the tree's, such as a partition killed
> with 137: the draft `requeue-a-landing-red-on-a-harness-fault`.

## Why the loop cannot satisfy it

The change keeps one train in flight and makes the next train carry every
queued lane, so trains grow: train29-1125 carried 10 lanes, train31-1125 12.
Until `coding-loop/FR-456` is built a red train holds all of them, and a
person sorts them out by hand. The stopgap `~/orch/trainq.sh` does exactly
that today (it moves every entry of a red train to `held/`), and the owner's
rule is that a recurring orchestrator step is automated in the platform.

`coding-loop/FR-456` (`prove-landings-in-measured-batches`, approved, task
4.1 unbuilt) halves a red batch, but it was written for a batch of at most K
of 8 entries picked by the lander, and it says nothing about the flight:
whether other trains may fly while the halves are proved, or whether a red
caused by the host or the base is split at all. Both decide whether this
change's own rule holds during a split. The two Non-Goals above put the split
and the host-red rule outside this change, so no task here may build them.

What the five red trains show (gate logs `~/orch/prepush-trainN-*.log`,
`~/orch/trainN-*.out`, events `~/orch/trainq/events.log`):

| train | lanes | red step | cause | lane |
|---|---|---|---|---|
| train24-1124 | 2 | `loop.rehearsal` | train harness: 14 approved changes not rehearsed; the train computed no rehearsal set (fixed by rehset-1125) | none |
| train27-1124 | 1 | `deps.audit` | base: new advisories on main's own locks (ash 3.38.0, db_connection 2.10.2); every train is red the same | none |
| train28-1124 | 1 | `affected` (overload rerun also red) | lane content: its lock raise left `lagrange_admin_kit` failing to compile on `@_spark_dsl_opts` | `draft/kitmove-1125` |
| train29-1125 | 10 | `sobelow` | lane content: `Misc.BinToTerm` at `packages/gatehouse/lib/gatehouse/tests/dep_builds.ex:92`, commit c5ed6776e | `land/train14-1124` |
| train31-1125 | 12 | `gettext` overload red, then `affected` and `test.quarantine` skipped | gate fault (an overload red that passed on rerun still blocked `affected`) plus a lane race (`DepBuilds.mark_stale` beside gettext's compile) | gate; `land/train14-1124` and `lane/sobfix-1125` |

Two of five reds were one lane's content, and a split would have found it:
train29 in at most 1 + 2*ceil(log2 10) = 9 proofs, landing nine lanes. Three
were not a lane's: halving train24 or train27 proves every half red (the
cause is in the base or the harness) and would hold an innocent lane as the
culprit. So the split needs the rule that an environment red reruns the whole
train instead of splitting it.

## Fault layer

Plan

The approved text leaves the red branch to another change and the host-red
rule to a draft, while the gap shows up only through this change's growing
trains.

## Proposed replacement

Replace the second sentence of `coding-loop/FR-850` with:

> A red train of more than one entry whose red is the tree's SHALL be split
> in two halves in queue order, the first half holding the first
> ceil(n/2) entries. Each half SHALL be proved in turn as the repository's
> one flight, with no other train started until the split ends (an express
> of `coding-loop/FR-851` excepted). A green half SHALL land as a train
> lands, and the next half SHALL be proved on the moved base. A red half of
> more than one entry SHALL be split the same way; a red half of one entry
> is the culprit and SHALL be held with step `prepush`, the red step and
> the log path. A proof whose tree was already proved SHALL reuse that
> verdict. A red that is the host's or the base's (the gate's overload
> verdict, a refusal at the door, a partition killed with 137, or a step
> that is also red on the train's base) SHALL rerun the same train once
> instead of splitting it; a second such red SHALL hold every entry with
> the cause. Every proof of a split SHALL append its `train_proof` row of
> `coding-loop/FR-853`.

Add a scenario:

> Scenario: a red train is split until its culprit is held
> GIVEN queued `a`, `b`, `c` and `d` in one train, `c` red at `sobelow`, and `e` queued during the flight
> WHEN the train's prepush is red at `sobelow`
> THEN `a` and `b` are proved and land, `c` and `d` are proved on the moved base and red, `c` alone is red and held naming `sobelow`, `d` alone is green and lands, `e` waits until the split ends, and five `train_proof` rows name the train

> Scenario: an environment red reruns instead of splitting
> GIVEN a train of `a` and `b` whose prepush is red at `deps.audit` and whose base is red at `deps.audit` too
> WHEN the flight ends
> THEN the same train is proved once more; red again, `a` and `b` are held naming `deps.audit` as the base's red, and no half was proved

In the proposal, the first Non-Goal keeps the batch size and the cheap tier
(`coding-loop/FR-455`, `FR-457`) with `prove-landings-in-measured-batches`;
the split of a red train moves here, and `coding-loop/FR-456` keeps the
lander's K-batch, calling this split for its red branch. The second Non-Goal
keeps the classification of further harness faults with
`requeue-a-landing-red-on-a-harness-fault`; the four causes above are this
change's.

New task 2.4, after 2.2: write the two scenarios first in
`packages/gatehouse_openspec/test/gatehouse/open_spec/land_train_split_test.exs`,
with the step runner scripted per entry and a base verdict, then add
`Gatehouse.OpenSpec.Land.Split` (a pure plan of the next proof from the
verdicts so far) and call it from task 2.2's red-train hold. Fault-injection
plan: split from the last entry only; the first scenario holds `d`. Second:
land a half only when both halves are green; `a` and `b` wait. Third: split
an environment red; the second scenario proves a half. Fourth: start the
next train between halves; `e` is proved before `d`.

## Behavior change?

**YES**

`coding-loop/FR-850/S2` keeps its outcome only for a one-entry train or a
second environment red; a red train of two tree-red entries now holds one
of them.

## Blast radius

coupled
Capabilities affected: landing, coding-loop

## Downstream regeneration required

- [ ] specs/landing/spec.md (`coding-loop/FR-850` and two scenarios, ids from `mix gatehouse.openspec.id_next`)
- [ ] proposal.md (the two Non-Goals, What Changes)
- [ ] design.md (D3, "Red train"; Risks, "A bigger train is likelier red")
- [ ] tasks.md (task 2.4)
- [ ] proposed/contract.yaml (the new scenario ids)
- [ ] `prove-landings-in-measured-batches`: `coding-loop/FR-456` names this split for its red branch (an SCR there)

## Alternatives considered

- Build `coding-loop/FR-456` task 4.1 as written. Rejected as the whole
  answer: it is bound to K of at most 8 and to the cheap tier and batch
  sizing of the same change, says nothing about the flight, and would split
  train24 and train27, holding an innocent lane each.
- Hold every entry and let a person re-enqueue the innocent ones. Rejected:
  that is the stopgap's manual step the owner asked to automate.
- Prove each lane of a red train alone. Rejected: n proofs for one culprit
  where halving needs at most 1 + 2*ceil(log2 n).

## Decision

By: person
Date: 2026-11-26
Rationale: accepted as recommended (the options were this replacement, `coding-loop/FR-456` task 4.1 as written, holding every entry for a person, and proving each lane alone; recommended: this replacement), decided by the orchestrator under the owner's standing order of 2026-11-25, quoted: "apply the recommended option of each open question as the owner's decision". The split lives in `Gatehouse.OpenSpec.Land.Split`, task 2.4. A refusal at the door keeps the requeue of the third sentence of `coding-loop/FR-850` and of `coding-loop/FR-850/S3`, so the rerun names the other three causes: the gate's overload verdict, a partition killed with 137, and a step that is also red on the train's base.
