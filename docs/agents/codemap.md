
# Codemap

Capability names: [`conventions.md`](conventions.md), "Naming". Each package is
a Mix project; the root `mix.exs` path-depends on all and runs the gates.

## `packages/` — the framework

`mix gatehouse.brief --codemap` prints the package table, generated from each
package's `mix.exs` description and `ops/layers.exs`; a row changes with them.

Spec ids (2026-11-05, `specify-the-core-before-more-tooling` 3.3): `lagrange_site` and `lagrange_browser` guard egress under a caller's destination policy, so they get requirement ids later, not an exemption.

Layers (ADR 0008): a package may name the layers below it, never above.
`ops/contexts.exs` assigns every directory its layer and rank; no L1
directory names an L2 module (`platform/FR-001`). (check: ops/test/promoted/make_the_platform_name_nothing_above/platform_names_nothing_above_test.exs)

Ranks (`platform/FR-012`): each L1 directory has a `rank:` in `ops/contexts.exs`
and names only L1 directories of lower rank. (check: ops/test/promoted/rank_the_platform_contexts/ranks_test.exs)

## Outside `packages/`

| Path | What |
|---|---|
| `openspec/specs/<capability>/` | How it behaves today |
| `openspec/changes/` | Work in flight; `archive/` is frozen (`archive/INDEX.tsv` maps ids) |
| `openspec/adr/` | Architecture decisions |
| `lib/` | `Lagrange.Workspace.Repo`, which the root's `ash_codegen` checks snapshots against |
| `ops/` | `lagrange_ops`: the gates (`Ops.Gates`), diff planner, source rules, test lanes and tiers (`ops/tiers.exs`), graph sources, `mix ops.*` |
| `ops/scripts/` | The merge driver `bookkeeping_merge.exs`, `ansible-lint.sh` |
| `ci/gate.gitlab-ci.yml` | GitLab gate jobs a product extends |

## Loop turns

| Path | What |
|---|---|
| `packages/lagrange_loop/lib/lagrange/loop/turn.ex` | `Lagrange.Loop.Turn`: the turn kind behaviour and `run/4`, the walls every kind keeps (`coding-loop/FR-2179`) |
| `packages/lagrange_loop/lib/lagrange/loop/turn/` | One module per kind, `registry.ex` (the kinds and `turn_kinds:`) and `ladder.ex` (`ladder:`, `coding-loop/FR-2181`) |
| `packages/lagrange_loop/usage-rules/turns.md` | How to declare a kind, add a product kind and set the ladder |

## Orchestrator commands

| Verb | Does |
|---|---|
| `mix gatehouse.lane.new NAME` | Makes and prepares the lane worktree `lane/NAME` (`testing/FR-1109`) |
| `mix gatehouse.seat.install` | Registers the repository on the seat and installs the daily LaunchAgent that prunes finished lane worktrees (`testing/FR-1342`) |
| `mix gatehouse.seat.prune` | Runs `mix gatehouse.lanes.prune` in every repository the seat registered (`testing/FR-1342`) |
| `mix lagrange.lanes` | One table of the lane worktrees: ahead, merged, age, dirty, change status (`coding-loop/FR-258`) |
| `mix gatehouse.openspec.approve CHANGE` | Approves a draft change |
| `mix lagrange.land BRANCH...` | Merges and proves in a `land/` tree, prints the push to `main` and `green` (`coding-loop/FR-249`) |
| `mix lagrange.ship BRANCH... [--log PATH]` | Each branch merged alone on `origin/main`, its affected tests, the push, `ls-remote` check and a decisions row; the full prepush queued after (`coding-loop/FR-256`) |
| `mix gatehouse.lane.done NAME` | Removes a lane merged into `origin/main`; refuses an unmerged one (`coding-loop/FR-257`) |
| `mix lagrange.loop status` | The loop's runs, figures and host profile |
