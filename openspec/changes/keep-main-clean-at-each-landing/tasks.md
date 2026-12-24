## 1. The register

- [ ] 1.1 Write `verification/FR-1123/S1` to `S4` first in `packages/gatehouse/test/gatehouse/warnings_test.exs` over a fixture tree with a register, one open and one archived change; red on `main`, where no register exists. Then add `Gatehouse.Warnings` (keys by design D2, rows by D1, `classify/2`) and the `warnings` step as a `Gatehouse.Check`, advisory, and `mix gatehouse.warnings`. Verify S1 to S4. Oracle: S2 matches the moved count to the same row, and S4 names 2027-01-05; a key that keeps digits fails S2. {tier: standard}
  Fault-injection: the key keeps digit runs, and then the 60-day limit is measured from the row's old date instead of the run's date.
  Caught-by: `packages/gatehouse/test/gatehouse/warnings_test.exs`.
- [ ] 1.2 Add `ops/baselines/warnings.tsv` with one row per warning a full run on `main` prints, owners and dates by the proposal's Q3, and register the step in `ops/lib/gates.ex`. Verify `mix gatehouse.warnings` prints no `unregistered` line on `main`. {tier: standard}
  {no-behavior: seed data for the step tested in 1.1}

## 2. Expiry and idle rows

- [ ] 2.1 Write `verification/FR-1125/S1` and `S2` first in `packages/gatehouse/test/gatehouse/warnings_test.exs`; red until the step judges dates and idle rows. Then fail the step on an expired row and, on a full run on the base, on an idle row, and make `mix fix` delete idle rows by design D4. Verify S1 and S2. Oracle: the second run of S2 passes and the register lost exactly one row; a fix that rewrites the file from the run's warnings also drops comments and fails S2. {tier: standard}
  Fault-injection: the expiry compares `<=` instead of `<`, and then idle rows are judged on a diff-scoped run.
  Caught-by: `packages/gatehouse/test/gatehouse/warnings_test.exs`.
- [ ] 2.2 Write `verification/FR-1125/S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_test.exs`; red until the queue reads the register. Then add the register's path to the queue's debt files. Verify S3 and `verification/FR-1068/S1`. Oracle: one item names both owners; reading only `testing/FR-929` debt files lists none and fails S3.
  Fault-injection: the register is omitted from the debt-file list.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_test.exs`.

## 3. The fold

- [ ] 3.1 Write `verification/FR-1126/S1` and `S2` first in `packages/gatehouse/test/gatehouse/report_warnings_test.exs`; red on `main`, which prints every warning. Then fold known warnings in `Gatehouse.Report` by design D3, with `--verbose` printing them. Verify S1 and S2. Oracle: the output of S1 holds neither warning's text and one `known warnings: 2` line; a fold applied per step prints two lines and fails S1. {tier: standard}
  Fault-injection: a step with known warnings keeps the `warned` status, and then the fold prints one line per step.
  Caught-by: `packages/gatehouse/test/gatehouse/report_warnings_test.exs`.

## 4. The landing

- [ ] 4.1 Write `verification/FR-1124/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_warnings_test.exs` over a fixture repository with a base and three lanes; red until the lander compares. Then call `Gatehouse.Warnings.classify/2` in the lander's full run on the merged tree and return the entry on a new warning. Verify S1 to S3. Oracle: S1's base head is unchanged and the entry is returned; comparing against the base's register instead of the merged tree's fails S3. {tier: standard}
  Fault-injection: the register is read from the base instead of the merged tree, and then a new warning is reported but the entry lands.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_warnings_test.exs`.
- [ ] 4.2 Write `verification/FR-1124/S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_warnings_test.exs`; red until the hand-back reports warnings. Then add the comparison's findings to the hand-back verdict. Verify S4. Oracle: the verdict is `failed` with the warning's key; a hand-back that only prints the warning returns `passed` and fails S4. {tier: standard}
  Fault-injection: the finding is printed without changing the verdict.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_warnings_test.exs`.
- [ ] 4.3 Turn the `warnings` step from advisory to failing. Verify `mix prepush` exits 0 on `main` and exits 1 on a fixture with an expired row. {tier: standard}
  {no-behavior: severity switch of the step tested in 1.1 and 2.1}

## 5. The sweep

- [ ] 5.1 Write `coding-loop/FR-158/S1`, `S3` and `S5` first in `packages/gatehouse/test/gatehouse/lanes/sweep_test.exs` over a fixture repository with merged and unmerged lanes, a clean and an unclean worktree, and a recording `git` on `PATH`; red on `main`, which keeps a merged branch without a worktree. Then add `Gatehouse.Lanes.Sweep` and `mix gatehouse.lanes.sweep [--dry-run]` by design D5. Verify S1, S3 and S5. Oracle: S3's recorded calls hold no `--force` or `-D`, and S5's refs and worktrees are byte-equal before and after; a sweep that passes `-D` to a squash-landed branch fails S3. {tier: standard}
  Fault-injection: branch deletion passes `-D`, and then branches a worktree holds are not excluded.
  Caught-by: `packages/gatehouse/test/gatehouse/lanes/sweep_test.exs`.
- [ ] 5.2 Write `coding-loop/FR-158/S2` and `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_sweep_test.exs`; red until the lander sweeps. Then call the sweep after each entry and print its counts, and delete the lander's one-lane removal. Verify S2 and S4. Oracle: S4's outcome is `landed`; a lander that raises on the sweep's error returns the entry and fails S4. {tier: standard}
  Fault-injection: the sweep's error is raised instead of printed, and then the sweep runs only after a landed entry.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_sweep_test.exs`.

## 6. Stale and abandoned lanes

- [ ] 6.1 Write `coding-loop/FR-159/S1` to `S3` first in `packages/gatehouse/test/gatehouse/lanes/sweep_test.exs` with commits dated by `GIT_COMMITTER_DATE`; red until the sweep reports ages. Then add the stale section. Verify S1 to S3. Oracle: S1 lists the 9-day lane first and omits the 1-day lane; sorting by branch name puts them in the wrong order and fails S1. {tier: standard}
  Fault-injection: the age is read from the author date of the first commit instead of the tip's committer date, and then the threshold is inclusive.
  Caught-by: `packages/gatehouse/test/gatehouse/lanes/sweep_test.exs`.
- [ ] 6.2 Write `coding-loop/FR-160/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/stale_lane_test.exs` over a fixture with a clean old lane, a conflicting old lane and a young lane; red until the queue lists lanes. Then add the `stale-lane` type to `PersonQueue` by design D6, folding lane-only items into `covers`. Verify S1 to S4. Oracle: after S2 runs the branch still exists, and S3 lists one item; a queue that lists the SCR apart lists two and fails S3. {tier: standard}
  Fault-injection: the conflict test reads `git merge-tree` exit status only, and then lane-only items are listed apart.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/stale_lane_test.exs`.
- [ ] 6.3 Rewrite the landing paragraph of `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-reviewer/references/landing.md` and the lane-cleanup paragraph of the orchestrator's `references/lanes.md` to name `mix gatehouse.lanes.sweep`. Verify the `prompt_names` step of `mix precommit`. {tier: standard}
  {no-behavior: prompt text; the named task exists by 5.1}

## 7. Gates

- [ ] 7.1 Confirm `verification/FR-1123` to `FR-1126` and `coding-loop/FR-158` to `FR-160` are still this change's (`mix gatehouse.openspec.id_next <capability> --peek` and the reservation file), renumbering if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-main-clean-at-each-landing --strict`. Verify each exits 0. {tier: standard}
  {no-behavior: gate runs; no logic}
