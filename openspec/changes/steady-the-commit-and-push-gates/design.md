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

Finding (2026-11-09, Elixir 1.20.4/OTP 29, the locked Spark): `get_opt` does not test `function_exported?/3`. It calls `product.fetch_opt/2` first, and that remote call autoloads a module on the code path exactly as `Code.ensure_loaded/1` does. The scenario test (`config_product_load_test.exs`) purges and deletes the product module, then reads an option. It passes on main without any load, so the oracle does not hold, and the helper was not kept. Spark raises "is not a Spark DSL module" only when the module cannot be loaded at all. A scratch VM shows one such case: a directory added with `Code.prepend_path(dir, cache: true)` before the `.beam` was written there. Then both the remote call and `Code.ensure_loaded/1` answer `{:error, :nofile}`. So D1 cannot fix the 2026-11-08 failure. Task 1.2 should, when the cold run fails, print `:code.which(Axonn.Product)` and `Code.ensure_loaded(Axonn.Product)` from the failing step, and the fix follows from what they show.

Cause (2026-11-09): Axonn's `_build/{dev,test}/lib/axonn_platform` survived the app's rename and held an older `Axonn.Product`. `Gatehouse.SourceRules.Telemetry` (and Axonn's `ConsumptionRows`) prepended every `_build/<env>/lib/*/ebin`, so the stale module won the code path for the rest of the VM. Deleting the directory made the gate green, and planting it back reproduced the failure. The rule now prepends only directories named by the project's app or `Mix.Project.deps_paths/0`.

### D2. Find the index writer before fixing it

Task 2.1 reproduces the failure: a staged change plus a failing step, with the index file's mtime and size checked before and after each step. Candidates, in order:
- the `elixir` plugin's commit hook;
- `Gatehouse.Maintain` (`git reset -q --hard HEAD` at line 275, which runs on a maintenance clone; confirm it never runs in the working tree);
- any step that runs `git add` without `GIT_INDEX_FILE`.

The fix makes that step use a copy of the index, as `tree_hash/1` does.

Finding (2026-11-09): not reproduced inside Lagrange's code. Each attempt started from a temporary repository with a staged change and compared `git diff --cached` before and after:
- Lagrange's `.githooks` (the gatehouse `pre-commit` and `commit-msg`) with a stub `mix` that fails or passes, then a `commit-msg` refusal, over a plain commit, `commit -a` and `commit <path>`: the index was unchanged each time. For `-a` and for a path, git hands the hook `GIT_INDEX_FILE=<git dir>/index.lock` or `next-index-*.lock`, which it rolls back when the hook fails.
- A hook that inits a scratch repository and commits in it with the inherited `GIT_INDEX_FILE` reaches the real index only through those lock files, and they are rolled back too.
- Every git call in `gatehouse`, `gatehouse_openspec` and `ops/lib` that writes an index was read. `tree_hash/1` and `PersonBranches` use a copy. `Bookkeeping.Lower` writes only on a green run with a clean tree. `Maintain` writes only on its own `maintenance/*` branch after a clean check. `Handback` and the plugin's `gate-worker.sh` work in their own worktrees. The plugin's `precommit.sh` runs `readonly` and `test_integrity`, neither of which calls git to write.
- Axonn has no git `pre-commit` hook. Its commit gate is the `elixir` plugin's PreToolUse hook, which runs `mix precommit` without git's hook variables.

What is left is a test in an affected suite that runs git in a directory under the checkout (`@tag :tmp_dir` writes under `packages/<p>/tmp/`) before its `git init`. Git then finds the enclosing checkout. A scan of the `tmp_dir` tests that run git found none without an init or a fixture, but the scan did not run them. 2.2 stays open until a reproduction names the writer.

### D3. Retry in the pre-push path

After a non-fast-forward rejection, `git pull --rebase` and then `mix prepush` run again. Prepush's recorded passes skip any step whose tree and inputs match. The retry is bounded at three attempts.

Alternative: a server-side queue. Rejected for now: it needs a host service, and the loops already push through the `green` ref (standing permission 4).

Placement (2026-11-09): a hook cannot retry the push it gates, so the retry wraps `git push`: `Gatehouse.Push`, run as `mix gatehouse.push [--remote R] [--branch B]` (default `origin main`). Each attempt is a plain `git push`, and the `pre-push` hook runs on each attempt. That hook runs `mix precommit` for a trunk push since prepush moved to the loop host. Recorded passes keyed by tree skip the steps that already passed on the rebased tree, so nothing new is needed for the rerun. After a failed push, the remote branch is fetched, and the push counts as "moved" only when the fetched tip is not an ancestor of HEAD. The rejection text is not used: a ref that moves while the hook runs is refused as a stale lock rather than as non-fast-forward. Any other failure, a red hook among them, stops at once with git's output. The rebase is `git rebase --rebase-merges FETCH_HEAD`, which keeps the lane merges `main` holds. A failed rebase is aborted, and the files `--diff-filter=U` lists are named.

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
