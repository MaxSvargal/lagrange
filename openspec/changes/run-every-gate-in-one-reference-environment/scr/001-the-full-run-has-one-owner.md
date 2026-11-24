# SCR-001: gates/FR-017 and FR-018 build a second keyless run beside gates/FR-010

Status: superseded

Superseded 2026-11-24 by person (owner: apply all proposals)

Recommended: accept; run `mix gatehouse.openspec.approve run-every-gate-in-one-reference-environment --reapprove --commit`, which moves `proposed/contract.yaml` over `contract.yaml`.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `gates/FR-017`, `gates/FR-018`
Iterations affected: 0 (found in the backlog review of 2026-11-10)
Cost to date on this criterion: $0.00

## Current text

> `gates/FR-017` - the reference machine's verdict is the record for the
> trunk. A machine with `GATEHOUSE_REFERENCE=1` SHALL run the full run of
> `gates/FR-010` from a fresh clone [...] and SHALL stamp the note
> `reference`. A full run on a machine without the marker SHALL stamp its
> note `advisory` [...]

> `gates/FR-018` - a nightly reference run covers everything once a day.
> Once per UTC day, the runner on a reference machine SHALL start a
> reference run (`gates/FR-017`) at the newest head of `main` [...]

## Why the loop cannot satisfy it

The verdict for `main` already has one place: the loop host's mirror runs
`prepush` after each push of `main` and moves `refs/heads/green` on a pass
(`deployment/FR-258`, `docs/agents/gates.md`). The keyless full run and its
block are `gates/FR-010` and `FR-011`, owned by
`block-the-next-landing-on-a-red-full-run`. A stamped reference run and a
nightly trigger would be a second owner of the same run, and a stamp would
decide nothing `green` does not.

## Fault layer

Spec

Two changes written the same week each claimed the keyless run of the
trunk.

## Proposed replacement

`gates/FR-017` and its scenarios S1 to S4 are removed. `gates/FR-018`
becomes:

> `gates/FR-018` - the daily run of every package is the keyless full run
> of the trunk. The run that covers every package of `main` with no
> recorded pass SHALL be the keyless full run of `gates/FR-010`, which
> `block-the-next-landing-on-a-red-full-run` owns and starts after each
> push of `main`. A machine that sets `GATEHOUSE_REFERENCE=1` SHALL start
> no second, nightly run of its own, and a day with no new head of `main`
> SHALL start no run.

with scenario S2 ("a quiet day starts nothing") kept and S1 and S3 removed
(the one-next-run rule is `gates/FR-010/S3`). Tasks 4.1 and 4.2 become one
task 4.1 for S2. `GATEHOUSE_REFERENCE` stays: it turns on the doctor of
`gates/FR-016` and the keep-going of `report-every-failure-in-one-run`.

## Behavior change?

**NO**

None of `gates/FR-017` or `FR-018` is built. What a person sees after a
push of `main` stays: the loop host proves it and moves `green`, and the
full run of `gates/FR-010` reports and blocks. No `reference` or `advisory`
word appears in a note or a prepush record.

## Blast radius

contained
Capabilities affected: gates

## Downstream regeneration required

- [x] contract.yaml (`proposed/contract.yaml`, `gates/FR-017/S1` to `S4`, `gates/FR-018/S1` and `S3` removed)
- [x] specs/gates/spec.md
- [x] tasks.md
- [ ] `report-every-failure-in-one-run` `gates/FR-021` names "the nightly run of `gates/FR-018`"; it reads as the full run now, and that change's owner may reword it

## Alternatives considered

- Keep the stamp only, to tell a Mac note from a server note: rejected,
  the full run runs on the loop host only, so every note is the server's.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: superseded; the reapproval 6a90a3ba32 (2026-11-10) moved the proposed contract over contract.yaml: gates/FR-017 is gone, FR-018 is the keyless full run with S2 only, and task 4.1 grades S2. The note about report-every-failure-in-one-run's gates/FR-021 wording is that change's to make.
Superseded-by: commit 6a90a3ba32 (Approve run-every-gate-in-one-reference-environment)
