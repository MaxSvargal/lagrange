# SCR-004: an answer reads the loop settings of the current base, not the pin's

Status: open
Covers: openspec/changes/pin-each-loops-inputs-at-its-start/tasks.md#2.2

Recommended: accept option A; resuming or answering a run loads the `loop:` settings of the base checkout as it stands, and the pin keeps the commit and the lock only.

<!-- Written by the agent of lane lgorphan-1220 on the owner's order of 2026-12-20. -->

## Trigger

Signature: contradiction with an owner's order
Criterion: `coding-loop/FR-298`, `coding-loop/FR-298/S4`, design D4, SCR-003
Iterations affected: 1 (lane/lgorphan-1220, item 2)
Cost to date on this criterion: $0.00

## Current text

`coding-loop/FR-298` (after SCR-003):

> Resuming or answering a run SHALL load the loop's settings from the
> pinned commit; when their hash differs from the pinned one, it SHALL not
> load them, SHALL leave the run waiting and SHALL name both hashes.

`coding-loop/FR-298/S4`: an answer to a loop pinned at A whose
`.gatehouse.exs` names gate G1, with `main` later naming G2, runs G1.

## Why the loop cannot satisfy it

On 178 on 2026-12-18 run 36609362 (RESHER, change 22, task 6.1) was pinned
at a commit whose `.gatehouse.exs` named `reviewer: "opus"`. The current
settings loader (`Lagrange.Loop.Config.independent!/2`) refuses that file
("[models: [reviewer:]] and [models: [coder:]] both run on opus"). Every
answer loaded the pinned file, raised, and the run stood for two days with
19 changes waiting on its change. A pinned settings file is code of an older
loader's contract: any later tightening of the loader breaks every waiting
run pinned before it, and no answer can repair it.

The owner ordered on 2026-12-20: "a resume and an answer delivery read the
loop config of the current base, never of the run's kept tree."

## Fault layer

Spec

## Proposed replacement

Option A (recommended): FR-298's settings sentence becomes

> Resuming or answering a run SHALL load the loop's settings from the base
> checkout as it stands, never from the pinned commit or the run's kept tree.

S4 becomes: GIVEN a loop pinned at A whose `.gatehouse.exs` names gate G1,
a waiting run, and a later commit on `main` that names gate G2; WHEN the
run's answer is delivered; THEN the run's check runs G2. D4 is removed; the
pin keeps `config` for the `base_merged` event only.

Option B: keep the pin, and on a load that raises fall back to the base's
settings. A pin that loads still runs older settings than the tree it
checks, and the two paths double the cases.

## Behavior change?

**YES**: an answer runs on the base's settings; `settings_refused` is no
longer recorded.

## Blast radius

local
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] specs/coding-loop/spec.md (`coding-loop/FR-298` settings sentence, S4)
- [ ] design.md (D4)

## Alternatives considered

- Option B. Not recommended: see above.

## Decision

Pending: the code on lane/lgorphan-1220 follows option A on the owner's order of 2026-12-20.
