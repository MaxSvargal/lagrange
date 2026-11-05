# SCR-001: `engine/FR-562` promises process defaults to every model-free flow, and only step-declared flows get them

Recommended: narrow the text to what the code does: a flow declared with `flow do step ... end` and no model step takes process defaults.

## Trigger

Signature: contradiction
Criterion: `engine/FR-562`

## Current text

> A flow with no model step takes process defaults.

## Why the loop cannot satisfy it

The transformer applies the defaults only to flows declared with steps; a role and stage flow keeps the agent defaults, which `engine/FR-573/S1` grades. Widening the code breaks S1's fixtures.

## Fault layer

Spec

## Proposed replacement

> A flow declared with `flow do step ... end` and no `:model` step SHALL take process defaults; a role and stage flow keeps its agent defaults.

## Behavior change?

**NO**

The narrowed text states what the code does today.

## Blast radius

contained
Capabilities affected: engine

## Alternatives considered

- Widen the code to every model-free flow. Rejected: it changes role and stage flows' defaults, and S1's fixtures, for no caller.
