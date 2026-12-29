# SCR-001: `coding-loop/FR-2062` names a steward `retry` entry that `main` does not have

Status: accepted

Recommended: accept; `Lagrange.Loop.MachineParks`, the watch's own retry of machine parks, runs the check and is the one mechanism.

## Trigger

Signature: contradiction
Criterion: coding-loop/FR-2061, coding-loop/FR-2062
Iterations affected: 0
Cost to date on this criterion: $0

## Current text

> A steward `retry` entry that lists `deps_behind_lock`, `slot_owner`, `disk_floor` or `host_load` SHALL run that kind's check on the host the run's loop runs on now before it retries.

> **THEN** the ask is addressed to the person with no machine kind

> its evidence names both lock hashes

## Why the loop cannot satisfy it

`Lagrange.Loop.Steward.Policy` admits no `retry` action: `coding-loop/FR-793`
and `FR-794` are not on `main`. Machine parks are retried by the watch
(`coding-loop/FR-795`, `FR-10465`), with a bound per task and one item once it
is spent. A second retry in the steward would start one run twice.

A check that must pass before a retry never passes for `deps_behind_lock` and
`slot_owner`: only the retry rebuilds the slot.

Every ask opens for the orchestrator on `main` and reaches a person through the
settle pass, so a healthy machine cannot keep "the person's" address.

A slot holds no hash of the lock its `deps` were fetched for. What it holds is
the commit of each git dependency.

## Fault layer

Spec

## Proposed replacement

> The watch's retry of machine parks (`coding-loop/FR-795`, `coding-loop/FR-10465`)
> SHALL run the check of a run parked with `disk_floor` or `host_load` on the host
> the run's loop runs on now. While it fails, the change's wait line SHALL name the
> kind and the evidence, and the watch SHALL NOT retry or count a retry. When it
> passes, or the kind is `deps_behind_lock` or `slot_owner`, the watch SHALL retry
> within its bound per task, and the runner SHALL rebuild the slot before the task
> starts when the kind is one of those two.

In `coding-loop/FR-2061`: "every ask but one of a harm or of a kind on the
escalation list" for "an ask addressed to the person"; "the ask keeps its kind"
for "SHALL keep its addressee"; "names the commit `deps` holds and the commit
the lock names" for "names both lock hashes".

## Behavior change?

**YES**

The watch retries, not the steward, and no policy entry enables the kinds.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/coding-loop/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for coding-loop/FR-2061, coding-loop/FR-2062 (written to the proposed text)

## Alternatives considered

- Wait for the steward's `retry` action: the parks go on asking for a decision
  nobody can take, and the watch would still need to leave them alone.
- Compare hex packages too: `mix.lock` and a fetched hex package share no value
  one read can compare, and the slot's own sync (`coding-loop/FR-2241`) already
  reads git dependencies only.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: The watch already retries machine parks; a second retry in the steward would start one run twice.
