## 1. Own environment

- [x] 1.1 Write `packages/gatehouse_openspec/test/claude_plugin/contract_guard_test.exs` and `session_mismatch_test.exs` first for `testing/FR-1035/S1` and `S2`, feeding hook JSON to the scripts. Verify red.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/contract-guard.sh -- the path pattern matched only `proposed/contract.yaml`
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/contract_guard_test.exs -- "testing/FR-1035/S1 a Write of a change's contract.yaml is refused naming the SCR template"
  Red before 1.2: 9 of 11 failed, the contract guard tests reading no `.claude/settings.json` and S2 reading no start context.
- [x] 1.2 Add Lagrange's `.claude/settings.json`, the contract guard script and the mismatch message by D4. Verify 1.1.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh -- the repository comparison replaced by a test that never holds, so no mismatch is named
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/session_mismatch_test.exs -- "testing/FR-1035/S2 another repository's session names both paths and the inactive hooks"
  Two checkouts are one repository when `git rev-parse --git-common-dir` agrees, so a lane worktree of the session's own project is told nothing (`testing/FR-1003`'s fixtures run that way).

## 2. Hand-back

- [x] 2.1 Write `packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs` first for `testing/FR-1034/S1` to `S3` with fixture repositories. Verify red.
  Fault-injection: packages/gatehouse/lib/gatehouse/handback.ex -- the merged tree's hash taken from the lane's head instead of the merge
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs -- "testing/FR-1034/S3 a clean merge passes and records the verdict under the merged tree"
  Red before 2.2: all 4 failed on the undefined `Gatehouse.Handback`.
- [x] 2.2 Write `mix gatehouse.handback` by D2 and name it in `docs/agents/gates.md` T4. Verify 2.1. Oracle: merging in the lane's own worktree passes S2's exit code and fails its "unchanged" assertion.
  Fault-injection: packages/gatehouse/lib/gatehouse/handback.ex -- the merge, the tree and the checks run in the lane's own worktree instead of the throwaway one
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs -- "testing/FR-1034/S2 a break only the merge shows fails, naming the compile error"
  The oracle held: S2 still returned an error naming `A.gone/0` and failed only on the lane's snapshot (`M  lib/a.ex`). The checks are `mix gatehouse.run prepush --json` with the lane's `deps/` and a copy-on-write clone of its `_build/`; the verdict lands in `Gatehouse.Verdicts` (`<git-common-dir>/gatehouse/verdicts.jsonl`).
- [x] 2.3 Write `packages/gatehouse_openspec/test/gatehouse/open_spec/renumber_test.exs` for `verification/FR-1031/S1` and `S2` first, then renumber drafts by D3 inside the hand-back. Verify both.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/renumber.ex -- the draft-only check skipped, so an approved change's id is renumbered too
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/renumber_test.exs -- "verification/FR-1031/S2 an approved id taken fails naming it and both changes, renumbering nothing"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/renumber.ex -- the lookahead after the id narrowed to `(?![0-9a-z])`, so `FR-200A` moved too
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/renumber_test.exs -- "an id inside a longer id or capability is left alone"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/renumber.ex -- the lookbehind before the id narrowed to `(?<![A-Za-z0-9])`, so `fixture-a-fixture-lane/FR-200` moved too
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/renumber_test.exs -- "an id inside a longer id or capability is left alone"
  Red before the module: S1 and S2 failed, the hand-back passing with `fixture-lane/FR-200` unmoved. `Gatehouse.Handback` calls `Gatehouse.OpenSpec.Renumber.run/3` when it is loaded and runs the trial merge again after the commit.

## 3. Background gate

- [x] 3.1 Write `packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs` for `testing/FR-1033/S1` to `S4` first. Verify red: S1's commit waits for the gate.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/precommit.sh -- the whole gate run in front of the commit, as before the change
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs -- "testing/FR-1033/S1 a commit returns at once and its verdict lands later"
  Red against the old hook: 5 of 6 failed; S1's commit took 30647 ms behind the 30 s gate.
- [x] 3.2 Split the precommit hook by D1, keeping `readonly`, `test_integrity` and the contract guard in front with `GATEHOUSE_ACTOR`, skipping the background part under `GATEHOUSE_LOOP`, and writing the verdict record keyed by tree hash. Verify 3.1, and record foreground gate time per lane-hour for the next wave as `MEASURED`.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/background-gate.sh -- the `GATEHOUSE_LOOP` check removed
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs -- "testing/FR-1033/S4 under the coding loop the commit is made and no gate starts"
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/precommit.sh -- the red-verdict refusal never taken
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs -- "testing/FR-1033/S2 a commit over a red verdict is refused naming it, the step and the file"
  `precommit.sh` refuses a commit on a red verdict (`--amend` builds on the parent) and runs `mix gatehouse.step readonly` and `test_integrity` as the agent; `Gatehouse.StepRun` runs those two shipped guards when no gate lists them, since Lagrange runs `test_integrity` inside `source_rules`. The contract guard stays the `PreToolUse` write guard of 1.2, which refuses before the edit exists. `background-gate.sh` (`PostToolUse`) queues the commit and starts `gate-worker.sh` detached, which runs `mix gatehouse.run precommit --json` in a shadow worktree and appends the verdict to `Gatehouse.Verdicts`' record. The worker does not take a `Gatehouse.Budget` slot yet. `docs/agents/measurements.md` holds the guards' wall time; the per-lane-hour figure waits for the next wave.

## 4. Brief

- [x] 4.1 Write `packages/gatehouse/test/gatehouse/brief_change_test.exs` for `testing/FR-1036/S1` first, then add `--change` by D5. Verify it, and record the brief's bytes for one open change as `MEASURED`.
  Fault-injection: packages/gatehouse/lib/gatehouse/brief/change.ex -- the whole proposal read instead of its Impact section, so a path its Why names brings in another context
  Caught-by: packages/gatehouse/test/gatehouse/brief_change_test.exs -- "testing/FR-1036/S1 a one-context change prints that context's brief and no other's"
  Fault-injection: packages/gatehouse/lib/gatehouse/brief/change.ex -- a doc's rules printed whatever its `paths:` front matter holds
  Caught-by: packages/gatehouse/test/gatehouse/brief_change_test.exs -- "testing/FR-1036/S1 a one-context change prints that context's brief and no other's"
  Needs-person: apply `openspec/changes/hand-back-a-lane-after-a-trial-merge/patches/gatehouse-brief.patch` to `.gatehouse.exs`, which is read-only to agents; it declares `brief:` over the nine packages under `lib/lagrange` with `ops/contexts.exs`, and without it `mix gatehouse.brief --change` in Lagrange stops naming the missing section.
  Red before the module: all 3 failed on the undefined `Gatehouse.Brief.main/3`. `Gatehouse.Brief.Change` maps each path to the context whose lib or test directory holds it and prints `Gatehouse.Brief.to_text/2` for each. A doc rule is printed when the doc's front matter `paths:` globs match a file of those contexts. Lagrange's `.gatehouse.exs` declares no `brief:` section, so `docs/agents/measurements.md` measures 4511 bytes for this change under a throwaway declaration of `packages/gatehouse`.
- [x] 4.2 Run `mix precommit`, `mix openspec.check` and `openspec validate hand-back-a-lane-after-a-trial-merge --strict`.
  Verify: `mix precommit` exit 0, `mix openspec.check` exit 0 (warned: `openspec/specs/testing/spec.md` is 160060 bytes against its row of 160000, on the base too), `openspec validate hand-back-a-lane-after-a-trial-merge --strict` valid, `mix gatehouse.openspec.ids` 0 collisions. `cited ids` first failed on the renumbering test's fixture ids under `platform`; they now sit under the fixture capability `fixture-lane`.
- [x] 4.3 Make the hand-back's checks see the lane's dependency files through the cloned `_build/`, test first. Verify it, then hand back this lane against `main`.
  Fault-injection: packages/gatehouse/lib/gatehouse/handback.ex -- links matched against the lane's `deps/` instead of the throwaway worktree's, so none was re-pointed
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs -- "a dependency's files resolve through the build's relative links"
  Red before the fix: the first real hand-back failed on tree `f874c287dc287bb863ec5a2b1a03ac74b46a19d1` because `lib/lagrange/tracing/sampler.ex` could not read `_build/dev/lib/opentelemetry_api/include/opentelemetry.hrl`. Mix links it as `../../../../deps/opentelemetry_api/include`, and the throwaway worktree has no `deps/`. `Gatehouse.Handback` now points each clone link that lands in that missing `deps/` at the lane's own.
