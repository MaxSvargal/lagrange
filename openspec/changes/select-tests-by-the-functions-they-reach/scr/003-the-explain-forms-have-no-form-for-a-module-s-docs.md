# SCR-003: the explain forms of `testing/FR-1297` have no form for a module's docs and types

Status: accepted

Recommended: accept; add `<path>: @doc` to the forms `--explain` prints, for a selection by a module's `{:docs, Module}` node.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `testing/FR-1297` (the `--explain` forms), against design.md Decision 1 (the `{:docs, Module}` node)
Iterations affected: 1 (task 2.2, 2026-11-16)
Cost to date on this criterion: $0.00

## Current text

specs/testing/spec.md, `testing/FR-1297`:

> With `--explain`, a selection by a node SHALL print it as
> `<path>: <Module>.<name>`, `<path>: @<name>` or `<path>: body`.

## Why the loop cannot satisfy it

Decision 1 gives each module a `{:docs, Module}` node that holds its
`@moduledoc`, `@doc`, `@typedoc`, `@spec`, `@type`, `@callback` and the
like. A test reaches it with all of a module (`@behaviour`, `use`, a
struct, a reflective call), so a change to a module's docs or types can
select a test through it. None of the three forms names such a node:

- `<path>: <Module>.<name>` is a function, and the docs node is none;
- `<path>: @<name>` is one user attribute, `{:attr, Module, name}`; the
  docs node merges many attributes, so no single name is the cause;
- `<path>: body` is the module's body outside its functions, which is a
  different node (`{:body, Module}`); printing `body` for docs would name
  a node that did not change.

Task 2.2 prints `<path>: @doc` (`Gatehouse.Tests.Closure.node_cause/2`).

## Fault layer

Spec

The requirement lists the explain forms for the nodes it had in view and
leaves out one node kind that the design defines and the key covers.

## Proposed replacement

specs/testing/spec.md, `testing/FR-1297`:

> With `--explain`, a selection by a node SHALL print it as
> `<path>: <Module>.<name>`, `<path>: @<name>`, `<path>: @doc` (the
> module's docs and types) or `<path>: body`.

No scenario changes. Scenario `testing/FR-002/S4` ("its line names a
changed node the test reaches") holds under both wordings.

## Behavior change?

**NO**

The selection and the keys are the same under both wordings. Only the
text of one explain line changes, and the current wording gives no
allowed form for that line: today the code prints `@doc`, which the
replacement makes a listed form.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] contract.yaml (none: the contract lists no explain form)
- [x] specs/testing/spec.md (`testing/FR-1297`, the sentence above)
- [x] tasks.md (none: task 2.2's note names the form)
- [x] tests for `testing/FR-1297` (none: no scenario prints the docs form)

## Alternatives considered

- Print `<path>: body` for the docs node: rejected, it names
  `{:body, Module}`, a node that did not change, and the person reading
  the line looks in the wrong place.
- Print `<path>: @<name>` with the first changed docs attribute (for
  example `@spec`): rejected, the hash is over the whole docs node, so
  the selection cannot say which attribute changed without a second hash
  per attribute, which the key does not need.
- Split the docs node into one node per attribute: rejected, a wider
  graph and key for an explain line; Decision 1 merges them on purpose.

## Decision

By: orchestrator, under the owner's standing permission 13
Date: 2026-11-16
Rationale: the docs node is defined by Decision 1 and selects tests; its explain line must name a listed form, and `@doc` points the reader at the node that changed. No behaviour change.
