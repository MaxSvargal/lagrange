## 1. One folder, one manifest

- [x] 1.1 Write `verification/FR-1118/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/person_files_test.exs` over a fixture tree; red on `main`, where no check exists. Then add `Gatehouse.OpenSpec.PersonFiles` (a `Gatehouse.Check`) by design D1 and D2 and register it in `mix openspec.check`, advisory. Verify S1 to S4. Oracle: S2 names both paths and S1 names nothing; a check reading only `patches/` misses the top-level patch and fails S2.
  Fault-injection: the outside-folder glob drops `*/*.patch`, and then the manifest reader stops at the first `---` line of a `.md`.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/person_files_test.exs`.
- [x] 1.2 Write `verification/FR-1118/S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_test.exs`; red until the queue reads `{person:` markers on ticked tasks. Then make `PersonQueue` read person files' manifests and done states, and markers on ticked and unticked tasks. Verify S5 and the existing `verification/FR-1065` to `FR-1068` tests. Oracle: the item disappears exactly when the `Done:` line appears; reading only unticked tasks lists nothing and fails S5.
  Fault-injection: ticked tasks are skipped, and then a `Done:` line without a date counts as done.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_test.exs`.

## 2. Across the branches

- [x] 2.1 Write `verification/FR-1119/S1`, `S4` and `S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/needs_person_branches_test.exs` over a fixture repository with a base, two unlanded lanes, one landed lane and a linked worktree with an uncommitted file; red on `main`. Then add the tree source of design D3 and `mix gatehouse.needs_person`. Verify S1, S4 and S5. Oracle: S5 compares `git status --porcelain` and every ref before and after; a reader that checks out a branch changes a ref log and fails S5.
  Fault-injection: the reader reads the working tree of a lane's worktree instead of its tree object, and then landed lanes are not excluded.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/needs_person_branches_test.exs`.
- [x] 2.2 Write `verification/FR-1119/S2` and `S3` first in the same file; red until items merge across trees. Then merge by id by design D4, and make `mix gatehouse.openspec.person` an alias of `--here` with its deprecation line. Verify S1 to S5. Oracle: S3's JSON has one item with three branches; a merge keyed by anchor and branch lists three items and fails S3.
  Fault-injection: items are deduplicated by anchor and branch instead of id, and then the `answered on` note is dropped.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/needs_person_branches_test.exs`.

## 3. Radius, recommendation and the question

- [x] 3.1 Write `verification/FR-1120/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/needs_person_question_test.exs`; red on `main`. Then add `blast_radius` and `branches` to items and the `--question` output by design D6. Verify S1 to S3. Oracle: the order in S2 is patch, approval, SCR whatever the input order; sorting by type instead of radius puts the approval first and fails S2.
  Fault-injection: the sort uses type before radius, and then an item without a recommendation is numbered.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/needs_person_question_test.exs`.
- [x] 3.2 Rewrite the batching paragraph of `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/questions.md` to ask from `mix gatehouse.needs_person --question`. Verify the `prompt_names` step of `mix precommit`.
  {no-behavior: prompt text; the named task exists by 2.1}

## 4. The SCR vocabulary

- [x] 4.1 Write `verification/FR-1121/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/scr_status_test.exs`; red on `main`. Then add `Gatehouse.OpenSpec.ScrStatus` (a `Gatehouse.Check`, advisory for archived SCRs) with the `scr_statuses:` map by design D5, update `priv/openspec/templates/scr.md`, and register the check. Verify S1 to S4. Oracle: S2 fails on `decided` and S1 passes on all four words; a check that accepts any value starting with a known word passes `decided-ish` text and fails S2's mutant row.
  Fault-injection: the status is matched as a prefix instead of a whole word, and then `superseded` passes without `Superseded-by:`.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/scr_status_test.exs`.
- [x] 4.2 Write `verification/FR-1121/S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_test.exs`; red until the command writes the section. Then change the `scr` item's command to set the status and write the decision section. Verify S5 and `verification/FR-1066/S1`. Oracle: after the command runs, `ScrStatus` reports nothing for the file; appending only a `Decision:` line leaves `Status: proposed` and fails S5.
  Fault-injection: the command appends a `Decision:` line without changing the status.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_test.exs`.

## 5. The migration

- [x] 5.1 Write `verification/FR-1122/S1` to `S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/needs_person_migrate_test.exs` over a fixture copied from the shapes on `main` (each status form, a top-level patch, a `patches/` patch named by a `Needs-person:` line); red on `main`. Then add `--migrate` and `--write`. Verify S1 to S5. Oracle: after the second run `git status --porcelain` is empty; a numbering that depends on the run's order renumbers on the second run and fails S5.
  Fault-injection: moves use `File.rename` instead of `git mv`, and then the decision's date is taken from the file's mtime.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/needs_person_migrate_test.exs`.
- [ ] 5.2 Run `mix gatehouse.needs_person --migrate --write` on `main`, one commit per change, and list every SCR the run marks `needs a person` in the hand-back. Verify `mix openspec.check` reports no `person files` or `scr status` finding.
  {no-behavior: data migration by the command of 5.1}
- [ ] 5.3 Turn `person files` and `scr status` from advisory to failing for open changes. Verify `mix openspec.check` exits 0 on `main` and exits 1 on a fixture holding `Status: decided`. {tier: standard}
  {no-behavior: severity switch of checks tested in 1.1 and 4.1}

## 6. Gates

- [x] 6.1 Confirm `verification/FR-1118` to `FR-1122` are still this change's (`mix gatehouse.openspec.id_next verification --peek` and the reservation file), renumbering if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate queue-every-persons-decision-in-one-place --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
