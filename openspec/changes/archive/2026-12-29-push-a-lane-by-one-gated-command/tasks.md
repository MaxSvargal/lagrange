## 1. The command

- [x] 1.1 Write `coding-loop/FR-495/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_push_test.exs` over a fixture repository with a linked worktree, a bare `server` remote and a `git` shim on `PATH` that records its argument lists; red on `main`. Then add `Gatehouse.OpenSpec.LanePush.check/1` and `mix gatehouse.lane.push` with the three checks of design D2. Verify S1 to S3. Oracle: in S1 the checks end before any `push` call is recorded; a branch test of `String.contains?` instead of the `lane/` prefix pushes `feature/lane/x` and fails S1; a verdict lookup by commit instead of tree accepts the earlier tree in S3.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex -- the branch test accepts any branch name.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex -- the verdict lookup ignores the gate and status.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/lane_push_test.exs -- (S1, S3).
- [x] 1.2 After 1.1, write `coding-loop/FR-495/S4` to `S6` first beside it; red until the push exists. Then add the one fixed push, the non-fast-forward refusal, the `ls-remote` check and the printed block of design D3 and D4, reading `Gatehouse.OpenSpec.Lane.report/1`. Verify S4 to S6 and S1 to S3. Oracle: S4 reads the recorded argument list for exactly `push server HEAD:refs/heads/lane/x`; a push that adds `--force` on rejection fails S5, and a second run that pushes again fails S6.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex -- the push gets `--force`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex -- the already-pushed skip is removed.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/lane_push_test.exs -- (S4, S5, S6).

## 2. The skills

- [x] 2.1 Write `coding-loop/FR-496/S1` and `S2` first in `packages/gatehouse_openspec/test/claude_plugin/lane_push_skill_test.exs`; red on `main`. Then change the "Never push" bullet and the "End the lane" bullet of `lagrange-lane-protocol/SKILL.md`, the hand-back section of its `references/handback.md`, and the lane start and review text of `lagrange-orchestrator/references/lanes.md` by design D5. Verify S1, S2 and the `prompt_names` step of `mix precommit`. Oracle: deleting the command's name from any of the three files fails its test, and a leftover "Pushing is a person's act" next to no exception fails S1.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md -- `mix gatehouse.lane.push` is renamed in the lane protocol.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lanes.md -- `mix gatehouse.lane.push` is renamed in the orchestrator reference.
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/lane_push_skill_test.exs -- (S1, S2).
- [x] 2.2 After the next orchestrated run of at least five lanes, count from the lane reports how many lane branches the orchestrator still pushed by hand and how many lanes refused to push, and record both in the design's Measurements with `MEASURED <date>`. {no-behavior: measurement only} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 3. Gates

- [x] 3.1 Run `mix gatehouse.openspec.id_next coding-loop --peek` and confirm `coding-loop/FR-495` and `FR-496` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate push-a-lane-by-one-gated-command --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
