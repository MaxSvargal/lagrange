## 1. Base

- [x] 1.1 Add the `base:` setting and one resolver (`--base`, then `base:`, then `main`) with the on-base test; verify `verification/FR-1003/S3` and `S5`; oracle: with `base: "develop"` unset, S3's step compares against `main` and finds nothing.
  `Gatehouse.Base` resolves the ref, says why a checkout is on it, and lists and reads the diff against it; `Gatehouse.Actor` reads `GATEHOUSE_ACTOR`. The S3 repository's oracle holds in `changes/2`: against `main` the branch lists no `.gatehouse.exs`. S3 is tagged with the read-only step (2.2) and S5 once all three steps exist (2.3) (design.md, Implementation notes). A named branch at the base commit is checked, not skipped; the spec's wider text goes to the owner as `scr/001-a-fresh-branch-at-the-base-skips-its-first-commit.md`.
  Fault-injection: `ref/1` reading `base:` before the caller's `--base`; the resolution-order test fails with `develop` for `release`. `Gatehouse.Gates.main/3` takes `base:` for the run; the flag itself lands in 3.1.
  Caught-by: `packages/gatehouse/test/gatehouse/base_ref_test.exs`.

## 2. Diff checks

- [x] 2.1 Add `Gatehouse.SourceRules.TestIntegrity` over the resolved base, with the actor from `GATEHOUSE_ACTOR`; verify `verification/FR-1002/S1`, `S2` and `S3`; oracle: one more `assert` line added in S1 turns the block into a pass.
  `Gatehouse.Actor` reads the actor and turns findings into a block or a report; `TestIntegrity` is listed in this repository's `source_rules:` and is also the `:test_integrity` step (design.md). The oracle as written still blocks (three removed, two added); two more lines pass, and that is the oracle test. Its first live run showed the two-dot diff of 1.1 wrong: the diff now starts at the merge base (design.md).
  Fault-injection: the assertion pattern narrowed to `\bassert\b`; S1, S3 and the `source_rules` test fail, since `refute` and `assert_raise` lines stop counting. Also `changes/2` diffing against the ref itself; the moving-base test fails.
  Caught-by: `packages/gatehouse/test/gatehouse/source_rules/test_integrity_test.exs`, `packages/gatehouse/test/gatehouse/base_ref_test.exs`.
- [x] 2.2 Add the `:readonly` step and its `readonly:` setting, and make `mix gatehouse.install` write `.gatehouse.exs` into it; verify `verification/FR-1003/S1` and `S2`.
  `Gatehouse.Readonly` is the `:readonly` step; `mix gatehouse.install` writes `readonly: [".gatehouse.exs"]` and puts the step on `precommit`. `verification/FR-1003/S3` is tagged here (1.1). This repository runs the step with no `readonly:` set, the owner's choice (design.md).
  Fault-injection: the globs read from the working tree only; S1 passes `:ok`, since the diff empties `readonly:` itself.
  Caught-by: `packages/gatehouse/test/gatehouse/readonly_test.exs`, `packages/gatehouse/test/mix/tasks/gatehouse_install_test.exs`.
- [x] 2.3 Add `Gatehouse.OpenSpec.TaskLedger` and `tick_requires:`; verify `verification/FR-1004/S1` and `S2`; oracle: the same diff with `GATEHOUSE_ACTOR` unset reports and ends `warned`.
  `Gatehouse.OpenSpec.TaskLedger.step/0` is the `task_ledger` gate step, which `Ops.Gates` runs in `precommit` after `readonly`; the oracle is its own test. `verification/FR-1003/S5` is tagged here: the read-only, task-ledger and test-integrity steps all end `skipped` on `develop` with `base: "develop"`. This repository sets no `tick_requires:` (design.md).
  Fault-injection: the ledger judging every ticked task, not only those the diff ticks; S2 and both base-tick tests fail. Also a changed line read as kept; the changed-text test fails.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/task_ledger_test.exs`.
- [x] 2.4 Export `GATEHOUSE_ACTOR=agent` from the plugin's `precommit.sh`; verify the plugin test sees it in the step's environment.
  The test's caller sets `GATEHOUSE_ACTOR=person`, so only the script's own export reads `agent`.
  Fault-injection: the export removed; the actor test reads `person`.
  Caught-by: `packages/gatehouse_openspec/test/claude_plugin_test.exs`.

## 3. The gate run

- [x] 3.1 Add `--base REF` and `--json` to `mix gatehouse.run`, the JSON line printed from `Gates.run/2`'s `on_result:` with the step's fix (`Gatehouse.Finding` has none; the step has one); verify `verification/FR-1005/S1` and `S2`; oracle: reading `fix` from each finding prints none in S2.
  `mix gatehouse.run` parses its switches with `OptionParser`; `Gates.main/3` passes `on_result:` to `run/2` and to `run_with_ledger/3`, which calls it after its own ledger row. A finding is read from the step's message: a `file:line:` line, a path the formatter lists, or a `file: message` line; a message with none is one finding with no file. ANSI colour is stripped and an absolute path made relative to the root (design.md).
  Fault-injection: `fix` left out of the line, as the oracle reads it from a finding; S2 fails with `nil` for the step's fix. Also `--base` dropped from `main/3`'s options; S1 reports nothing against `develop`.
  Caught-by: `packages/gatehouse/test/mix/tasks/gatehouse_run_test.exs`.

## 4. Gates

- [x] 4.1 Run `mix precommit` and `openspec validate grade-what-an-agent-changed --strict`.
  Both pass after merging `main` (e1bf5900); `readonly`, `task_ledger` and the `source_rules` test integrity rule run in `precommit`.

## 5. Owner answer

- [x] 5.1 (attended) The owner answers `scr/001-a-fresh-branch-at-the-base-skips-its-first-commit.md` (accept the proposed text of `verification/FR-1003`, or keep it); a spec edit follows the answer as its own task, since `openspec/specs/**` is read-only to agents. Verify: the SCR records the decision and date, and `verification/FR-1003/S5` passes under the text chosen; oracle: a `Gatehouse.Base.skip/2` that skips a named branch at the base commit fails S5.
  Decided by the owner (2026-11-05): the proposed text is accepted, and `Gatehouse.Base.skip/2` follows it (design.md).
  Answered 2026-11-05: accepted (owner, 2026-11-05), recorded in the SCR's `## Decision`; `verification/FR-1003`'s base sentence in `specs/verification/spec.md` now reads as the SCR proposed. `base_ref_test.exs` passes 10 of 10 under it.
  Fault-injection: `on_base/2` skipping any HEAD at the base commit, a named branch included; "is nil on a named branch not yet committed to" fails (9 of 10).
  Caught-by: `packages/gatehouse/test/gatehouse/base_ref_test.exs`.
