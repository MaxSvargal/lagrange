## Context

`Gatehouse.Config.validate/1` (`packages/gatehouse/lib/gatehouse/config.ex:414-427`)
lets a module under `extensions:` claim and validate its own key. It cannot
fill keys of other sections. `OutsideCalls`, `OwnerLookup` and `StageKills`
read `source_rules: [http:, owner:, stages:]` and check nothing when a key
is absent, so a product that leaves them out silently loses the rules.

| Evidence | Where |
|---|---|
| checkout path for the rows | Axonn `axonn@3c750c545:.gatehouse.exs:1` |
| framework rows | Axonn `axonn@3c750c545:.gatehouse.exs:129-131`, `:139-166`, `:178` |
| upstream path | Reelsberry `reelsberry@9cc7d9279:.gatehouse.exs:52` |
| rules that skip with no row | `gatehouse/lib/gatehouse/source_rules/owner_lookup.ex:21`, `outside_calls.ex:20`, `stage_kills.ex:20` |

## Goals / Non-Goals

Goal: the framework's facts live in the framework, and a product writes
only its own. Non-goals are in the proposal.

## Decisions

### D1 - `defaults/0` on an extension, merged under the file

`Gatehouse.Config.read/1` evaluates `.gatehouse.exs`, takes each loaded
module of `extensions:` that exports `defaults/0`, and deep-merges its
sections under the file's: a keyword merges key by key, any other value in
the file replaces the default whole. Two extensions defaulting one key
fail the read naming both. Enforcement:
`packages/gatehouse/test/gatehouse/config_defaults_test.exs`
(`gates/FR-067/S1` to `S3`).

Rejected: a `Gatehouse.Framework.Lagrange` module in `gatehouse`, which
names the framework in a package that ships alone; defaults inside each
rule module, which still needs the framework's file paths.

### D2 - The rows live in `lagrange_gen`

`lagrange_gen` already holds `LagrangeGen.TestHygiene`, the hygiene rows,
and every product takes it in `:dev` and `:test`, where gates run. Paths
come from `Mix.Project.deps_paths()` for `lagrange_kernel` and
`lagrange_resource`, relative to the product root, so `LAGRANGE_PATH`
moves them. Outside a Mix project the module returns `[]`.

### D3 - The explain output names the source

`mix gatehouse.config KEY --explain` prints `extension LagrangeGen.GateDefaults`
for a defaulted value, so an author can see why a rule runs.

## Reuse record

| Need | Reused | Why not new |
|---|---|---|
| a package contributing to config | `extensions:` and `Gatehouse.Config.Section` | the existing hook |
| hygiene rows | `LagrangeGen.TestHygiene` | already the row source |
| path resolution | `Mix.Project.deps_paths/0` | follows `LAGRANGE_PATH` |
| new code | the merge, `defaults/0`, `LagrangeGen.GateDefaults` | nothing supplies another section's keys |

## Risks / Trade-offs

- [A default turns on a rule a product never ran] -> the rows equal what
  both products write today; the adoption tasks run `mix precommit` before
  and after with the same verdict.

## Migration Plan

1. Ship D1 and D2.
2. Each product adds the extension and deletes its rows.
