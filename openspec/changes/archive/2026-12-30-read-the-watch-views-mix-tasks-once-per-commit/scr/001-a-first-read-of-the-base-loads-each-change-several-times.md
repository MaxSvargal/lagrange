# SCR-001: a first read of the base loads and parses every change several times

Status: accepted

Recommended: accept the addition: `coding-loop/FR-417` bounds the reads of a base, not only its `git grep` calls.

## Trigger

Signature: omission
Criterion: `coding-loop/FR-417/S1`
Iterations affected: 0 (found on the loop host, 2026-12-28)
Cost to date on this criterion: $0.00

## Current text

> it SHALL read the Mix tasks its view defines
> (`verification/FR-1178`) at most once per commit of the view

## Why the loop cannot satisfy it

The text bounds one kind of read. A watch that restarts loads the change tree
three times for one tick, parses the metadata of each change again each time
and asks `git check-ignore` about every directory of the tree. On the loop
host this took 13 minutes for Lagrange and 5 for RESHER, and no run started
meanwhile. Each pin raise restarts the watch.

## Fault layer

Spec

The requirement names the Mix tasks only.

## Proposed replacement

Add to `coding-loop/FR-417`:

> A tick that reads a base SHALL open each `.openspec.yaml`, `tasks.md` and
> `contract.yaml` of that base at most once. The parsed metadata and
> contracts SHALL be kept by their content outside the watch's process, so a
> restarted watch parses only a text it has not seen.

Add two scenarios:

> #### Scenario: a first tick opens each file once {#coding-loop/FR-417/S5}
> - **GIVEN** a fixture repository with eight changes, each depending on the ones before it
> - **WHEN** a new watch ticks for the first time
> - **THEN** each change's `.openspec.yaml`, `tasks.md` and `contract.yaml` was opened exactly once
>
> #### Scenario: a restart parses only what changed {#coding-loop/FR-417/S6}
> - **GIVEN** metadata that an earlier process read and kept
> - **WHEN** a new process reads the same text and then a changed text
> - **THEN** the YAML parser ran for the changed text only

## Behavior change?

**NO**

The watch decides the same. It reaches its first decision sooner.

## Blast radius

isolated
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)

## Alternatives considered

- A store keyed by the tree id of the commit. Rejected: a moved base has a
  new tree id and would be read whole again; content keys keep every file
  the commit left alone.
- Keep the watch running over a pin raise. Rejected: a new pin is new code.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: It bounds the first read of a base, measured 118 s before and 28.7 s after.
