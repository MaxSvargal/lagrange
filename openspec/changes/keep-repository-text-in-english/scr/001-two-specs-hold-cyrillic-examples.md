# SCR-001: two living specs hold Cyrillic examples an agent may not translate

Status: superseded

Superseded 2026-11-24 by person (owner: apply all proposals)

Recommended: accept as a translation-only edit by the person: each Cyrillic example becomes English prose or an escape; behaviour NO.
Covers: openspec/changes/keep-repository-text-in-english/tasks.md#4.1

## Trigger

Signature: contradiction
Criterion: task 4.1 of this change; the two `text: [allow:]` entries for the agents and assets specs

## Current text

> `agents/FR-489/S1`, `assets/FR-019/S1` and `assets/FR-023/S1` write a non-Latin product or file name in Cyrillic in their WHEN, GIVEN and THEN lines.

## Why the loop cannot satisfy it

The living specs are read-only to agents, so the translation task 4.1 asks for is a person's edit.

## Fault layer

Spec

The text rule forbids Cyrillic; the three scenarios predate it.

## Proposed replacement

> Each scenario names the non-Latin value in prose ("a product named in Cyrillic") or as escapes, and the archived copy under `changes/archive/2026-10-29-declare-deliverables-with-spark/specs/agents/spec.md` follows. The two `text: [allow:]` entries then go.

## Behavior change?

**NO**

The tests feed the same non-Latin bytes; only the prose that describes them changes.

## Blast radius

contained
Capabilities affected: agents, assets

## Alternatives considered

- Keep the allow entries for good. Rejected: the two specs stay the only Cyrillic text in the repository, and every reader needs a translation.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: superseded; the approved change translate-the-agents-and-assets-specs MODIFIES agents/FR-489, assets/FR-019 and assets/FR-023 with escapes and English glosses, rewrites the archived copy and drops the two text allow entries at its archive (its tasks 2.1 to 2.3), as task 4.1 here already records.
Superseded-by: change translate-the-agents-and-assets-specs
