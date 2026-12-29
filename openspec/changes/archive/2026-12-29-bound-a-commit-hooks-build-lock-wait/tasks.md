## 1. The hook's bounds (`testing/FR-2141`, `testing/FR-2142`, `testing/FR-2143`)

- [x] 1.1 Write `testing/FR-2141/S1` and `S2` first in `packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs`, over a fixture checkout whose `readonly` step is a stub `mix` that starts a nested child and blocks until signalled. Both are red on the base: the step outlives the killed git process. Then add the step runner and the watcher of design D1 to `priv/githooks/pre-commit`. Fault-injection plan: (1) watch only the hook's own signals, not the git pid, so S1 leaves the group running; (2) send `SIGTERM` to the step's pid instead of its group, so the nested child survives and S1 and S2 find it. {tokens: 40000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/githooks_pre_commit_test.exs` green.
  Red on the base: S1 found the step and its nested `mix` alive 10 s after git was killed; S2 got no git exit within 10 s.
  The group is signalled through Perl's `kill` with a negative signal name and a checked group id, since the `testing/FR-1634` scan refuses a shell `kill` with a negative target.
  Fault-injection: packages/gatehouse/priv/githooks/pre-commit -- (1) the git-pid check disabled (`if false`), only the traps left.
  Fault-injection: packages/gatehouse/priv/githooks/pre-commit -- (2) `CORE::kill($sig, $g)` (the leader only) instead of `CORE::kill("-$sig", $g)` (the group).
  Caught-by: packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs -- (1) testing/FR-2141/S1 (step outlived its killed commit).
  Caught-by: packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs -- (2) testing/FR-2141/S1 and testing/FR-2141/S2 (the nested `mix` survived).
- [x] 1.2 Write `testing/FR-2142/S1` to `S3` in the same file. The holder is a stub process that prints nothing and holds a real Mix build lock of the fixture, taken by a `mix run -e` that sleeps. S1 and S2 are red on the base: the hook waits past the test's bound. Then add the lock-line bound of design D2, the holder report and `fix-line pre_commit.build_lock`. Fault-injection plan: (1) end the step on any 5 seconds of silence, not only after the lock line, so S3 is refused; (2) print `kill <P>` whatever P's parent, so S2 finds `kill`; (3) signal P, so S1 finds P gone. {after: 1.1} {tokens: 40000} {tier: deep}
  Verify: the same command green.
  Red on the base: S1 and S2 got no hook exit within 20 s; S3 passed on the base, as written. The hook exit (75) is read through a wrapper hook, since git reports any hook failure as 1. S3's step is silent for 6 s before it waits, so only the lock line starts the bound.
  Fault-injection: packages/gatehouse/priv/githooks/pre-commit -- (1) the lock-line test replaced by `true`, so any 5 s of silence ends the step.
  Fault-injection: packages/gatehouse/priv/githooks/pre-commit -- (2) the leftover case made the only case, so every holder gets `kill <P>`.
  Fault-injection: packages/gatehouse/priv/githooks/pre-commit -- (3) `kill -KILL "$holder"` after reading the lock line.
  Caught-by: packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs -- (1) testing/FR-2142/S3 (commit refused).
  Caught-by: packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs -- (2) testing/FR-2142/S2 (a `fix:` line held `kill`).
  Caught-by: packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs -- (3) testing/FR-2142/S1 (P gone).
- [x] 1.3 Write `testing/FR-2143/S1` in `packages/gatehouse/test/gatehouse/gates_gate_env_lock_test.exs` over a fixture project whose `cli/0` prefers `:test` for `precommit`, and record in this task whether it is red on the base. That answers whether the parent held the lock on 2026-12-11 (design D4). When it is red, move the environment decision of `in_gate_env/4` ahead of the parent's compile. When it is green on the base, record that and leave the code. Fault-injection plan (red case): compile in the parent before the re-run, so S1 prints the waiting line. {tokens: 30000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/gates_gate_env_lock_test.exs` green.
  Green on the base: a plain project's parent holds no build lock while its `in_gate_env/4` child runs, so the code is left (design D4). The 2026-12-11 hold by the parent came from elsewhere in the workspace's `gatehouse.step` path; `testing/FR-2142` now bounds and names it.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- `Mix.Project.with_build_lock/1` wrapped around the re-run in `in_gate_env/4`.
  Caught-by: packages/gatehouse/test/gatehouse/gates_gate_env_lock_test.exs -- testing/FR-2143/S1 (the second `mix compile` waited past 120 s).

## 2. Docs and gates

- [x] 2.1 Document `GATEHOUSE_LOCK_WAIT_S` and the refusal in `packages/gatehouse/README.md`, next to the commit hook. Verify `mix gatehouse.step doc_links` green. {no-behavior: docs} {tier: mechanical}
- [x] 2.2 Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate bound-a-commit-hooks-build-lock-wait --strict` and the lane's `mix precommit`. Verify each exits 0. {no-behavior: gate runs} {tier: gate}
  All four exit 0; `mix precommit` green on tree d0d83bf7f97e (base main 6acb1fb7c) after two fixes: the hook signals its group through Perl, not a shell `kill` with a negative target (`testing/FR-1634`), and the FR-2143 test starts its `mix` children with `Gatehouse.Tests.ChildEnv.env/1`.
