## 1. Prove the move

- [x] 1.1 Add `ops/scripts/check_split.exs` that reads `openspec/specs/testing/spec.md` and this change's four deltas and checks that every ADDED block equals the living block byte for byte, every REMOVED id has exactly one ADDED block, no id is in two capabilities, and none of the 26 ids of `split-the-testing-capability` is moved. Verify `elixir ops/scripts/check_split.exs split-the-testing-spec-by-subject` exits 0. Oracle: one changed word in a block of `specs/test-kit/spec.md` makes it exit non-zero and name the id; a block with its trailing blank line trimmed is reported as a byte difference. {tokens: 40000}
  Verify: `elixir ops/scripts/check_split.exs split-the-testing-spec-by-subject` exited 0 (92 blocks, 92 removed, 26 ids untouched).
  Fault-injection: openspec/changes/split-the-testing-spec-by-subject/specs/test-kit/spec.md -- one word of the testing/FR-024 block changed ("twice" to "once")
  Caught-by: ops/scripts/check_split.exs -- exit 1 with "testing/FR-024 (test-kit): byte difference from the living block"
  Fault-injection: openspec/changes/split-the-testing-spec-by-subject/specs/test-kit/spec.md -- the blank line before the testing/FR-025 block deleted
  Caught-by: ops/scripts/check_split.exs -- exit 1, byte difference naming testing/FR-024 (the block whose trailing blank line was trimmed)
- [x] 1.2 Rescan the open changes: for each `openspec/changes/*/specs/*/spec.md` outside the archive, list the `testing/FR-*` ids it ADDS or MODIFIES that this change removes. Verify the list is exactly the ten ids of design D3, and a new hit stays in `testing` and is added to that table. Oracle: a draft that modifies a moved id and is not in the table is named by the scan. {tokens: 25000}
  Verify: the scan of the 23 open changes that MODIFY a testing id lists none of the 92 moved ids; ids 048, 076, 053, 934, 009, 923, 1003 of the ten are still MODIFIED by open changes and stay in testing, 1112, 936 and 1013 are named by open changes only in prose or as a reference. No new hit; the table of D3 is unchanged.

## 2. Archive in a scratch worktree

- [x] 2.1 In a scratch worktree, run `openspec archive split-the-testing-spec-by-subject --yes`, then `mix gatehouse.openspec.lock --write`. Verify the sorted id-and-digest pairs of `openspec/specs/obligations.lock` equal those on the base, and `wc -c` of the four specs reports `testing` below 90000 and each new spec below 60000, all under the 160000 `spec_cap:`. Oracle: a block the archive re-wraps changes its digest, so the sets differ by that id. {tokens: 30000}
  Verify: archived in this lane worktree; the sorted 3367 id-and-digest rows of obligations.lock equal the base's, the 913 requirement ids equal the base's; wc -c: testing 81263, gates 34534, test-isolation 35320, test-kit 49258, all under 160000 (the Purposes of 4.1 were written in this commit).
  Fault-injection: ops/scripts/check_split.exs input -- a word changed in one moved block (see 1.1)
  Caught-by: ops/scripts/check_split.exs -- the digest of a re-wrapped block would differ the same way; the lock comparison names the id
- [x] 2.2 Verify the sorted ids of `openspec/specs/**/spec.md` equal the base's, that `mix gatehouse.openspec.ids` reports 0 collisions and no misfiled id, and that `mix gatehouse.openspec.check` reports no `SpecBytes` finding. Oracle: a REMOVED entry with no ADDED block drops an id from the set, which the comparison names. {tokens: 20000}
  Verify: sorted requirement ids equal the base's (913 each, diff empty); `mix gatehouse.openspec.ids` reports 0 collisions; `mix gatehouse.openspec.check` reports no SpecBytes finding (the other findings are base ones, and ArchiveIndex, fixed by `archive_index --write` in 2.1). No behavior changed, so no fault-injection pair; the oracle was not run.
- [x] 2.3 Prove no citation dangles. Collect the `testing/FR-NNN` ids named in `packages`, `ops`, `docs` and `.gatehouse.exs` and the `unlinked_scenarios.baseline` rows. Verify the count of files naming a moved id is 241 on the base and in the scratch worktree, the diff of the two file lists is empty, and every cited id is held by a living spec (`mix gatehouse.openspec.ids` source-citation step, `testing/FR-298`). Oracle: removing one moved block from the archived spec makes the step name each file that cites it. {tokens: 30000}
  Verify: files naming a moved id under packages, ops, docs and the gatehouse config: 245 on the base 266418863 and 245 in the archived tree (the proposal's 241 was measured on an older base), the two lists have an empty diff, the unlinked-scenarios baseline among them; the source-citation step of `mix gatehouse.openspec.ids` reports no dangling id. No behavior changed; the oracle was not run.

## 3. Writers

- [x] 3.1 Add one sentence to `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lanes.md`: a requirement about a gate run goes under `specs/gates/`, one about determinism or isolation under `specs/test-isolation/`, one about the kit or its fixtures under `specs/test-kit/`, each with an id from `mix gatehouse.openspec.id_next` for that capability. Verify `mix gatehouse.doc_rules` reports no new finding. Oracle: the sentence written with a rule word and no check tag is reported. {tokens: 10000}
  Verify: `mix gatehouse.doc_rules` reports "every rule names its check; 34 unenforced (ceiling 34)", no new finding.
  Fault-injection: lanes.md -- the new sentence rewritten with a rule word (MUST), then in bold
  Caught-by: none -- `mix gatehouse.doc_rules` did not report either form (it does not scan this reference file), so the oracle does not hold as written; the sentence stays plain prose with no rule word

## 4. Gates

- [x] 4.1 In the archive commit, write each new spec's Purpose and rerun `mix gatehouse.openspec.lock --write`. Verify the lock diff changes no digest. {tokens: 10000}
  Verify: the Purposes of gates, test-isolation and test-kit are written in the archive commit; `mix gatehouse.openspec.lock --write` after them leaves the lock unchanged (git status clean, every requirement matches its row).
- [x] 4.2 Run `openspec validate split-the-testing-spec-by-subject --strict`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check`, `mix precommit` and `mix gatehouse.openspec.approve split-the-testing-spec-by-subject --by orchestrator --check`. {no-behavior: gate runs; no logic} {tokens: 10000}
  Verify: `mix gatehouse.openspec.ids` 0 collisions; `mix gatehouse.openspec.check` has no SpecBytes finding (only base findings: SpecRefs verification/spec.md:1038, PersonFiles, ScrStatus); `mix precommit` green on 266418863; `openspec validate` and `approve --check` ran after the archive and answer "no open change" (they apply to the open change, whose deltas the archive already applied).
