# SCR-003: 33 Evidence: lines in Lagrange's living specs link an archive this repository does not hold

Recommended: accept: a person rewrites the 33 lines; `gatehouse.openspec.evidence --check` stays out of Lagrange's gate list until then; behaviour NO.
Covers: openspec/changes/move-the-openspec-process-tasks-into-gatehouse-openspec/tasks.md#2.3

## Trigger

Signature: contradiction
Criterion: `verification/FR-1071`: `--check` fails on each `Evidence:` line whose link does not resolve

## Current text

> `--check` SHALL fail naming each paragraph it would move, and each `Evidence:` line whose link does not resolve, and SHALL change no file.

## Why the loop cannot satisfy it

The task finds no paragraph to move and none unanchored in Lagrange, but 33 `Evidence:` lines in accounts, assets, deployment, metering and model-access link `../../changes/archive/<change>/...` for changes archived before the repository split (the earliest change in Lagrange's archive is dated 2026-10-28). One more, `deployment/spec.md:371`, reads `Evidence: .` with no link. `openspec/specs/**` is read-only to agents, so `--check` cannot pass in Lagrange as the spec reads, and it does not join `list(:openspec_check)`.

## Fault layer

Spec

The rule is right; the pointers predate the split.

## Proposed replacement

The person rewrites each of the 33 lines to the archived delta's URL in the repository that holds it, or deletes a line whose change Lagrange no longer cites, and deletes `Evidence: .` at `deployment/spec.md:371`. `mix gatehouse.openspec.evidence --check` lists every line to edit. Then a later change adds the check to `list(:openspec_check)`.

## Behavior change?

**NO**

## Blast radius

contained
Capabilities affected: accounts, assets, deployment, metering, model-access

## Alternatives considered

- Resolve the links against a sibling checkout named in `consumer_roots:`. Rejected: the check would pass or fail by what else is on the machine. A URL link is accepted unchecked, as the task does for any link with a scheme.
