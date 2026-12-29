## 1. One clone (`testing/FR-2057`)

- [x] 1.1 Write `testing/FR-2057/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tree_test.exs`, with a `cp` {tier: standard}
  shim on `PATH` for S2 and S3 as `packages/lagrange_loop/test/lagrange/loop/task_gate_snapshot_mtime_test.exs` does.
  Then `packages/gatehouse/priv/bin/gatehouse-clone-tree` (whole or nothing, flag by `uname -s`, `-p` always, the
  stamp) and `Gatehouse.Tree.clone/2`. {tokens: 30000}
  Verify: `mix test packages/gatehouse/test/gatehouse/tree_test.exs` passes; `shellcheck -S warning` on the script.
  Fault-injection: packages/gatehouse/priv/bin/gatehouse-clone-tree -- drop `-p` from the plain fallback
  Caught-by: packages/gatehouse/test/gatehouse/tree_test.exs -- "a cp without copy-on-write still keeps mtimes" (testing/FR-2057/S2)
  Fault-injection: packages/gatehouse/priv/bin/gatehouse-clone-tree -- copy straight into TO instead of a partial directory
  Caught-by: packages/gatehouse/test/gatehouse/tree_test.exs -- "a failed copy leaves nothing" (testing/FR-2057/S3)
  Fault-injection: packages/gatehouse/priv/bin/gatehouse-clone-tree -- hash the target's `mix.lock` path instead of the source's
  Caught-by: packages/gatehouse/test/gatehouse/tree_test.exs -- "a clone keeps mtimes and stamps the build" (testing/FR-2057/S1)
- [x] 1.2 Move the nine sites onto it: `Gatehouse.Tree.clone/2` in `commit_gate.ex`, `handback.ex`, `tests/repeat.ex`,
  `worktrees/add.ex`, `lane_new.ex` (with `-H`) and `task_gate.ex`; the script in `prepare_deps.exs`, and through one
  `clone_tree` in `gate-lib.sh` for `gate-worker.sh` and `session-start.sh`; `lagrange.upgrade.ex` as the open question
  decides. Delete each site's own flag list. {tokens: 40000}
  Verify: `mix test` on each touched module's test file, among them
  `packages/lagrange_loop/test/lagrange/loop/task_gate_snapshot_mtime_test.exs`, passes.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/task_gate.ex -- restore its own `cp -R` without `-p`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/task_gate_snapshot_mtime_test.exs -- the snapshot keeps mtimes under a cp that refuses `-c` and `--reflink`

## 2. The rule (`testing/FR-2058`)

- [x] 2.1 Write `testing/FR-2058/S1` to `S3` first in {tier: standard}
  `packages/gatehouse/test/gatehouse/source_rules/tree_copy_test.exs`, then the rule for shell files in
  `Gatehouse.SourceRules.Shell` and for `.ex`/`.exs` sources beside it, exempting only the script. After 1.2 the
  repository has no finding. {tokens: 25000}
  Verify: that test file and `packages/gatehouse/test/gatehouse/source_rules/shell_test.exs` pass; `mix gatehouse.step
  source_rules` reports no `deps`/`_build` copy.
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules/shell.ex -- match only `-R`, not `-r`
  Caught-by: packages/gatehouse/test/gatehouse/source_rules/tree_copy_test.exs -- "a shell copy of `deps` is refused and the clone script is not" (testing/FR-2058/S2)
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules/shell.ex -- report every `File.cp_r` call
  Caught-by: packages/gatehouse/test/gatehouse/source_rules/tree_copy_test.exs -- "another recursive copy passes" (testing/FR-2058/S3)
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules/shell.ex -- ignore the piped source of a `File.cp_r`
  Caught-by: packages/gatehouse/test/gatehouse/source_rules/tree_copy_test.exs -- "an Elixir copy of `_build` is refused and names the clone" (testing/FR-2058/S1)

## 3. Gates

- [x] 3.1 {no-behavior: gate runs} Run `mix precommit`, `mix openspec.check` and `openspec validate {tier: standard}
  clone-every-gate-tree-through-one-function --strict`. Verify each exits 0. {tokens: 10000}
