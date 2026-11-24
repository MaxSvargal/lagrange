## Context

Shared `ops/lib` paths, with lines differing in each direction, Lagrange then Axonn: `gates/source_rules.ex` 4/4, `mix/tasks/ops.layers.ex` 2/3, `ops.reference_layers.ex` 2/2, `reference_layers.ex` 3/2, `tier_lanes.ex` 14/12, `checks.ex` 13/1, `layers.ex` 43/19, `test_put_env.ex` 29/21, `package_tests.ex` 2/145, `gates/source_rules/core.ex` 16/192, `diff_scope.ex` 89/37, `lanes.ex` 148/177, `gates/runs.ex` 381/111, `gates.ex` 397/93.

## Goals / Non-Goals

**Goals:** one copy of each generic rule, with data separated from code.

**Non-Goals:** a plugin system for gates. A product's `.gatehouse.exs` already names rule modules.

## Decisions

### D1. Sort each file three ways

Generic code moves as is. Mixed files split so the code moves and a data file stays: `source_rules/core.ex`, `diff_scope.ex`. Files that are mostly data remain per product: `lanes.ex`, `gates/runs.ex`, `gates.ex`. Rejected: a shared `ops` package, which would just be Gatehouse with a worse name and another dep.

### D2. Tasks move by group

| Group | Lines | To |
|---|---|---|
| `openspec.{ash.sync,ash.verify,evidence,hygiene,next,archive.ready,scenario.skeleton}`, `verify.change` | 4,849 less `mutants.check` (task 1.1 records the rest) | `gatehouse_openspec` |
| `mutants.check` | - | none: deleted by its product (`run-mutation-testing-on-demand-and-weekly`, amended 2026-11-14) |
| `lint.comments*`, `lint.{examples,tautology,max_runs,untested_actions}`, `docs.{refs,links,reads}`, `migrations.check` | 2,759 | `gatehouse` |
| `merge_check`, `main_failures`, `migration_layers`, `platform_mechanics` | see task 1.1 | `gatehouse` |

Moved tasks keep their names, so aliases change only where they name a path. Any Axonn word in moved code becomes configuration.

### D3. Deploy hooks are product files at fixed points

`host.deploy` runs `ops/host/hooks/<point>.sh` when present, at `before_release`, `after_release` and `converge`, and passes declared options. Axonn's checkout, `lagrange-pin.sh` and role converge become hooks. Axonn's `--gateway` is not a hook: `deployment/FR-091` keeps the gateway out of a deploy, and `encapsulate-the-sandbox-libraries` lifts it as `mix host.gateway`, deleting Axonn's branch in its task 5.1. Rejected: templating the script per product, which hides what runs. Task 3.1 proves this on Axonn's diff without the `--gateway` branch.

### D4. Enforcement

| Rule | Mechanism |
|---|---|
| No copied tooling | `FR-927` gate comparing a product's `ops` paths to what the framework ships, built by `flag-a-product-copy-of-the-framework` (`testing/FR-1204`, SCR-002) |
| One hook source | `gatehouse.githooks --check` from `stop-the-gates-reporting-green` |
| No forked deploy | `FR-927` covers `ops/host/deploy.sh` too |

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Gatehouse.PackageSurface`, `Gatehouse.Bookkeeping` | Adopted for moved rules. |
| `gatehouse.githooks` | Adopted. Axonn's hand-rolled install goes. |
| `host.deploy`'s "prefers the product's copy" | Replaced by hooks. |
| Reelsberry's data-only `ops` | Adopted as the target shape. |
| `Ops.Gates` split in `.gatehouse.exs` | Kept for product rule lists. |

## Risks / Trade-offs

- [Moved tasks pull deps into Gatehouse] → `gatehouse` must stay dependency-light, so task 1.1 records each task's deps and a task that needs Ash stays in `gatehouse_openspec`.
- [Hooks hide a deploy step] → The deploy prints each hook it runs.
- [Lagrange and Axonn divergence holds a real fix] → Task 1.2 reads each diff and keeps the better side.

## Migration Plan

Move to Gatehouse first with both copies present. Then delete Lagrange's, then Axonn's through its pin. Rollback is a revert per step.

## Open Questions

None that change what gets built.
