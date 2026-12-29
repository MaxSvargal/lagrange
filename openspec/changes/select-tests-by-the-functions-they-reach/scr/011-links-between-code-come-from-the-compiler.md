# SCR-011: links between code come from the compiler

Status: accepted

Recommended: accept; keep the nodes, the key, the replay and the way back, and take the links between code from `testing/FR-12202`.

## Trigger

Signature: rules that guess from source text miss calls and grow
Criterion: `testing/FR-1296` (the edges), against tasks 4.1 and 5.2
Iterations affected: 0
Cost to date on this criterion: not measured

## Current text

specs/testing/spec.md, `testing/FR-1296`:

> From a node's code:
>
> - a remote call or capture of `M.f` SHALL reach `M`'s function `f`, or all
>   of `M` when `M` defines no `f`, or all of the longest defined prefix of
>   an unknown `M`;

> - a local call or capture, or an atom naming a local function, SHALL reach
>   that function, or that name in each module the caller imports directly
>   or through a `use`;

## Why the loop cannot satisfy it

Source text does not show a call that a macro writes, that a `~H` template
makes or that configuration names. Task 4.1 is open for that reason. MEASURED
2026-12-29: two more rules, not committed, left 94 missed calls in
`lagrange_admin_kit` where the compiler's record leaves none. In gatehouse the
parser selects a mean of 298.5 tests per changed file and the compiler's
record 106.3 (`build-one-dependency-graph-from-the-compiler`, design,
Evidence).

## Fault layer

Spec

## Proposed replacement

> From a node's code, the links to functions, bodies and modules SHALL be
> those of `testing/FR-12202` and `testing/FR-12204`, and those of
> `testing/FR-12205` for a file with no compiler record. The text SHALL give
> the links to an attribute, to the docs and to a file named in a literal, by
> the rules below.

The bullets on calls, module values, task names, structs, `use` and local
names go. The bullets on `@name` and on file literals stay. All of a module
keeps its meaning. The scenarios stay as they are and grade the new links; one
that fails is a difference to decide in task 2.3 of the new change.

## Behavior change?

**YES**

Under `GATEHOUSE_CLOSURE=node` the selection changes. The default stays
`module`.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] specs/testing/spec.md (the paragraph and bullets above)
- [x] design.md (Decisions 2 and 3)
- [x] tasks.md (1.3, 4.1, 5.2 and 6.1 wait for
  `build-one-dependency-graph-from-the-compiler#2.3`)

## Alternatives considered

- Add the two rules and go on: rejected, see the figures above.
- Withdraw this change and write its nodes and key again elsewhere: rejected.
  That part is built and graded.

## Risk

The default waits for the graph. The links need a compiled tree, and a file
with no record is widened to the module links.

## Decision

By: the owner, in chat
Date: 2026-12-29
Rationale: approved with the dependency graph change; the default mode does not move, and the replay of task 4.1 still has to report no miss.
