# SCR-001: a string that holds a module name links to it

Status: accepted

Recommended: accept; the text then matches the rule the graph already applies.

## Trigger

Signature: omission
Criterion: `testing/FR-12204`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

specs/testing/spec.md, `testing/FR-12204`, last sentence:

> A string in a test file that is the full name of a module SHALL link to that
> module.

## Why the loop cannot satisfy it

It can, with more missed links. A test also names a module inside a longer
string: a snippet of source it compiles, or a message it expects.

MEASURED 2026-12-29 over the call traces of four packages. With the rule
narrowed to a string that is a whole name, these calls are outside the closure
of the test file that made them, and are inside it otherwise:

| package | missed calls added | example |
| --- | --- | --- |
| gatehouse | 4 | `telemetry_test.exs` to `Gatehouse.SourceRules.Telemetry` |
| lagrange_admin_kit | 6 | `pages_test.exs` to `LagrangeAdminWeb.ProductAdmin.Verifiers.*` |
| lagrange_kernel | 7 | `durable_signal_test.exs` to `Lagrange.Outbox.Listener` |
| lagrange_engine | 25 | |

The narrow rule lowers the mean number of tests a library file of the package
selects by 0.5, 0, 0.8 and 0.

## Fault layer

Spec. The sentence states one form of the string and leaves out the other.

## Proposed replacement

> A string in a test file that is or holds the full name of a module SHALL link
> to that module.

## Behavior change?

**NO** for the code: it links both forms today. The requirement gets wider.

## Blast radius

isolated. Capabilities affected: testing.

## Downstream regeneration required

- [x] contract.yaml: none; it holds no statement text
- [x] specs/testing/spec.md: the last sentence of `testing/FR-12204`
- [x] tasks.md: none

## Alternatives considered

- Narrow the code to the text. It loses the 42 calls above for at most 0.8
  tests per library file.
- Leave the text. A later reader then takes the wider rule for a fault.

## Decision

By: orchestrator (standing permissions item 1, no behaviour change)
Date: 2026-12-30
Rationale: the wider rule is what the graph does and what the call traces need. contract.yaml holds no statement text, so it needs no edit.
