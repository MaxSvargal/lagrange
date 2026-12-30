# SCR-001: the rule on platform tasks also catches tasks that do not land

Status: accepted

Recommended: accept; the text then says what the requirement's own title says.

## Trigger

Signature: contradiction
Criterion: `landing/FR-013/S1`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

specs/landing/spec.md, `landing/FR-013`, last sentence:

> A `mix lagrange.*` task defined only in the platform's `ops/` SHALL stand in a shipped skill only on a line that also names the command a product has.

and its scenario: "a line naming such a task without `mix gatehouse.hotfix.land` fails".

## Why the loop cannot satisfy it

The lane protocol lists five generators that live in `ops/` (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md:87`), such as `mix lagrange.gen.change`. They do not land anything. Read literally, each of those lines would have to name the landing command.

## Fault layer

Spec. The sentence leaves out the word that the title and the first sentence hold: the rule is about landing.

## Proposed replacement

> A `mix lagrange.*` task that lands branches and is defined only in the platform's `ops/` (`lagrange.ship`, `lagrange.land`) SHALL stand in a shipped skill only on a line that also names the command a product has.

Scenario S1 keeps its id: GIVEN the shipped skills and the landing tasks defined in `ops/lib/mix/tasks/`.

## Behavior change?

**NO** for either landing command. The skill test reads fewer lines.

## Blast radius

isolated. Capabilities affected: landing.

## Downstream regeneration required

- [x] contract.yaml: none; it holds no statement text
- [x] specs/landing/spec.md: the last sentence and the GIVEN of S1 of `landing/FR-013`
- [x] tasks.md: none

## Alternatives considered

- Name the landing command beside each generator. It tells a reader nothing true about generators.
- Take the generators out of the skill. A lane of the platform uses them.

## Decision

By: orchestrator (standing permissions item 1, no behaviour change)
Date: 2026-12-30
Rationale: The generators of `ops/` land nothing; the narrowed text says what the title says.
