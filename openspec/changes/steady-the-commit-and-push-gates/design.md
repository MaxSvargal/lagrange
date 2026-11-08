## Context

The motivation is in proposal.md, under Why.

- `Lagrange.Config.product_fact/2` and `product_name/0` call `Spark.Dsl.Extension.get_opt/3` on the configured product module. `get_opt` raises "is not a Spark DSL module" when `function_exported?(module, :spark_dsl_config, 0)` is false. `function_exported?/3` does not load a module.
- `mix precommit` runs its steps side by side in one VM under `MIX_ENV=test` and `--no-start`, so nothing boots the application and nothing loads the product.
- A step passes when some other step touched the product first. Otherwise it fails. On 2026-11-08 Axonn's `source_rules`, `lint.examples` and `axonn.observability.check` failed through `Lagrange.Observability.Declarations.all` → `Lagrange.Engine.Config.pipelines` → `Lagrange.Config.product_fact`. Preloading `Axonn.Product` before the run made all three pass.
- `Gatehouse.Gates.tree_hash/1` already works on a copy of the index (`GIT_INDEX_FILE`). The step that emptied the real index is not yet known.

## Goals / Non-Goals

**Goals:** the three behaviours in the spec.

**Non-Goals:** reordering or serializing precommit's steps. Each step should be correct alone, not depend on a lucky order.

## Decisions

### D1. `Code.ensure_loaded/1` in `Lagrange.Config` before every `get_opt`

This is a single private helper used by `product_name/0`, `product_fact/2` and any other read of the product DSL in the module.

Alternative: preload the product in the precommit runner. Rejected, because that fixes one caller and leaves every `--no-start` task exposed.

### D2. Find the index writer before fixing it

Task 2.1 reproduces the failure: a staged change plus a failing step, with the index file's mtime and size checked before and after each step. Candidates, in order:
- the `elixir` plugin's commit hook;
- `Gatehouse.Maintain` (`git reset -q --hard HEAD` at line 275, which runs on a maintenance clone; confirm it never runs in the working tree);
- any step that runs `git add` without `GIT_INDEX_FILE`.

The fix makes that step use a copy of the index, as `tree_hash/1` does.

### D3. Retry in the pre-push path

After a non-fast-forward rejection, `git pull --rebase` and then `mix prepush` run again. Prepush's recorded passes skip any step whose tree and inputs match. The retry is bounded at three attempts.

Alternative: a server-side queue. Rejected for now: it needs a host service, and the loops already push through the `green` ref (standing permission 4).

### Reuse record

- `Gatehouse.Gates.tree_hash/1` and its recorded passes: reused, so D3's rerun is cheap.
- `GIT_INDEX_FILE` copy pattern from `tree_hash/1` and `Gatehouse.OpenSpec.PersonBranches`: reused for D2's fix.
- `Spark.Dsl.Extension.get_opt/3`: kept; D1 only loads the module first.
- `coalesce-green-proofs-to-the-newest-main` (open change): considered for D3. It coalesces proofs on the loop host and does not retry a workstation push, so it is not adopted.

### Enforcement

- `FR-1164`: a `lagrange_resource` test that purges the product module and then reads one option.
- `FR-1165`: a `gatehouse` test in a temporary repository with a failing step.
- `FR-1166`: a `gatehouse` test with a bare remote that moves between prepush and push.

## Risks / Trade-offs

- [A retried push lands a tree no full prepush ran on] → the rerun covers every step whose inputs changed, and recorded passes are keyed by tree, so a step skips only on a tree it already passed.
