# SCR-002: the shared `ops/lib` files and the copy gate have later, narrower homes

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

Recommended: accept: tasks 2.2, 2.3 and 2.4 hand the gate engine, the suite ledgers and the copy gate to the three changes that now specify them; `testing/FR-927` and its contract are unchanged; behaviour NO.

Covers: openspec/changes/keep-one-copy-of-the-tooling/tasks.md#2.2, #2.3, #2.4

## Trigger

Signature: contradiction
Criterion: `testing/FR-927`
Iterations affected: 0 (found in a planning audit on 2026-11-12; tasks 2.2 to 2.4 have not run)
Cost to date on this criterion: $0.00

## Current text

`tasks.md`:

> - [ ] 2.2 Move the `lint`, `docs` and `migrations` group and the four `ops/lib` tools to `gatehouse`, with tests; verify `mix test` there and `mix precommit` in Lagrange.
> - [ ] 2.3 Split and move the shared `lib` files; verify `mix prepush` in Lagrange; oracle: the moved code holds no `axonn` word.
> - [ ] 2.4 Add the copy gate; verify `testing/FR-927/S1` and `S2`, and that Reelsberry passes unchanged.

## Why the loop cannot satisfy it

An audit of Axonn at `0b9ecfdd9` against Lagrange `e0e5e1e19` found that the 14 shared `lib` files and the generic `ops/lib` tools need decisions this change's design does not make: which side's scheduler, layer source, tier tolerance and lane partitioning win (`gates.ex` 389 lines only in Axonn and 463 only in Lagrange; `lanes.ex` 153/473), and where code that reads AshPostgres resources may live given gatehouse stays dependency-light. Three drafts now specify them with requirement ids and diff evidence:

- `move-the-gate-engines-into-gatehouse` (`testing/FR-1193`, `FR-1195` to `FR-1198`, `FR-1206`): `gates.ex`, `gates/runs.ex`, `lanes.ex`, `diff_scope.ex`, `layers.ex`, `reference_layers.ex`, `test_put_env.ex`, `checks.ex`, `package_tests.ex`, `gates/source_rules/core.ex` and their `ops.*` tasks.
- `move-the-suite-ledgers-into-gatehouse` (`testing/FR-1199` to `FR-1203`): `merge_check`, `main_failures`, `golden_repair`, `migration_layers`, `escrow`, `generated_deps`; `tier_lanes.ex` is deleted.
- `flag-a-product-copy-of-the-framework` (`testing/FR-1204`): the copy gate by path, module name and content. Its task 2.1 writes `testing/FR-927/S1` and `S2` in this change's contracted test, `test/gatehouse/product_ops_test.exs`.

Running 2.2 to 2.4 as written would move the same files twice, under two plans.

## Fault layer

Plan

Tasks 2.2 to 2.4 were sized before the files' diffs were read; task 1.2 ("read each of the 14 diffs") is the step that found the size. `testing/FR-927` is unchanged.

## Proposed replacement

`tasks.md`:

> - [ ] 2.2 Move the `lint`, `docs` and `migrations` group to `gatehouse`, with tests; verify `mix test` there and `mix precommit` in Lagrange. The `ops/lib` tools move under `move-the-suite-ledgers-into-gatehouse`.
> - [ ] 2.3 Done when `move-the-gate-engines-into-gatehouse` has archived; verify that change's task 4.2 is checked. Oracle: `git grep -l 'defmodule Ops\.' -- ops/lib` lists none of the 14 files.
> - [ ] 2.4 Done when `flag-a-product-copy-of-the-framework` task 2.1 is checked; verify `testing/FR-927/S1` and `S2` in `test/gatehouse/product_ops_test.exs`, and that Reelsberry passes unchanged.

## Behavior change?

**NO**

The same files move to the same package, and `testing/FR-927` is met by the same test file. Only the change that carries the work differs. The three drafts add requirements of their own, which are new behaviour decided on those drafts, not here.

## Blast radius

coupled
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/
- [x] tasks.md (regenerate, do not hand-patch): 2.2, 2.3, 2.4
- [x] design.md: the D-table rows for "No copied tooling" name `flag-a-product-copy-of-the-framework`
- [ ] tests

## Alternatives considered

- Fold the three drafts into this change. Rejected: this change is approved with a contract; adding eleven requirements to it would re-open its approval, and the drafts can land in parallel lanes.
- Keep 2.2 to 2.4 and drop the drafts. Rejected: the tasks carry no decision on which side's behaviour wins, which is the larger half of the work.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept as recommended; move-the-gate-engines-into-gatehouse, move-the-suite-ledgers-into-gatehouse and flag-a-product-copy-of-the-framework are open drafts on main (0 of 10, 11 and 6), so tasks 2.2 to 2.4 hand the moves and the copy gate to them, 2.2 keeps its person marker, the design row names the copy gate's change, and FR-927 and the contract stay.
