## 1. Spec sizes

- [ ] 1.1 Put the question to the owner as one SCR (`openspec/templates/scr.md`) with sizes re-measured on the `main` of that day by `mix gatehouse.openspec.bytes`: which subject leaves `coding-loop` (design D7 lists three, measured 2026-11-16 at 49656, 20954 and 12190 bytes), and which second subject leaves `verification` under the cap after the move of `bring-the-other-specs-under-their-bytes-ceilings` (180009 - 19250 = 160759 bytes). Verify the SCR records the decision and date. {no-behavior: planning only} {tokens: 30000}
- [ ] 1.2 After 1.1, and before any requirement of this change reaches `main`, run the move script of `split-the-testing-capability` once per chosen subject so each moved requirement keeps its id, text and scenarios byte for byte. Verify `mix gatehouse.openspec.bytes` reports no spec over the cap and `mix gatehouse.openspec.lock --write` changes no digest. Oracle: one changed word in a moved block makes the script's `--check` exit non-zero. {tokens: 100000}

## 2. The loop command line

- [x] 2.1 Write `coding-loop/FR-512/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/schema_check_test.exs` with a database missing the `items.target` migration; red while `approve` raises the Postgrex error. Then add the one pending-migrations read of design D1 before dispatch in `Mix.Tasks.Lagrange.Loop`, exempt `setup`, and return the same text from the MCP tool dispatcher. Verify the three scenarios pass. {tokens: 60000}
  written, not run (no-check mode); the check reads schema_migrations against priv/repo/migrations; setup and the mcp server start skip it, each tool call takes it
- [x] 2.2 Write `coding-loop/FR-513/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/mcp_stdout_test.exs`, starting the server as a subprocess and reading its first bytes; red while `==> muontrap` appears on standard output. Then apply design D2: start with output redirected to standard error and skip the rebuild check when the build is current. Verify both scenarios pass on a stale and a current build. {tokens: 60000}
  written, not run (no-check mode); the step alias runs the dependency compile of `lagrange.loop` on stderr, and the vendored muontrap runs make only when a source is newer than its port
- [x] 2.3 Write `coding-loop/FR-514/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/pool_files_test.exs`, with a scripted `lagrange-as` that records the user and arguments; red while the loop runs no repair and a permission error leaves a `.removed-*` directory. Then add the end-of-turn repair and the removal fallback of design D3, and the `status` line. Name any new `loop_host` role file in the proposal of the change that lands it. Verify the scenarios pass. {tokens: 90000}
  written, not run (no-check mode); the turn script repairs as the pool user after the CLI ends (group of the worktree, since the loop reads no group name), the runner and gc remove through Lagrange.Loop.PoolFiles, and status prints "Not removable:" lines; no new loop_host role file

## 3. Lane and gate tooling

- [x] 3.1 Write `coding-loop/FR-515/S1` to `S4` first in `packages/gatehouse_openspec/test/task_commit_claim_test.exs` with a fixture remote; red while `task_commit` takes no claim. Then take the claim in `Gatehouse.OpenSpec.TaskCommit` by design D4, reusing the claim code of `mix lagrange.loop claim`, and name the claim in the lane protocol's commit paragraph. Verify the scenarios pass. {tokens: 70000}
  written, not run (no-check mode); `mix gatehouse.openspec.task_commit` takes the claim through `Gatehouse.OpenSpec.ChangeClaim.take/3` (IdClaims, as `lane.new --change` does) before the commit, so the runner, which holds its own claim, is unaffected
- [x] 3.2 Cut `docs/agents/measurements.md` to the newest line per heading, move the rest to `docs/measurements/2026.md` under the same headings, and verify `mix docs.rules` reports the page within its row of 2676 bytes. Oracle: a line left on the page that is not the newest of its heading is reported. {no-behavior: moves recorded text between two pages} {tokens: 30000}
  Done in `judge-tests-by-work-not-host-speed` task 4.1: the page keeps one line per heading, and the sections past its rules moved whole to the year file.
- [ ] 3.3 Write `gates/FR-023/S1` to `S3` first in `packages/gatehouse/test/mix/tasks/gatehouse_measured_test.exs`; red while the task does not exist. Then add `mix gatehouse.measured` and the finding of S2 to `docs.rules`. Verify the scenarios pass. {tokens: 60000}
- [ ] 3.4 Write `gates/FR-024/S1` to `S3` first in `packages/gatehouse/test/gatehouse/memory_bound_test.exs` with scripted peaks and loads; red while the first peak fails the gate. Then add the confirming run of design D6 where the gate applies `verification/FR-905`. Verify the scenarios pass and a step within its bound runs once. {tokens: 70000}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate fix-seven-loop-and-lane-gaps-found-on-1116 --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
