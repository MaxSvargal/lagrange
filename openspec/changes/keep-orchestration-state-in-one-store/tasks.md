## 1. The classes

- [ ] 1.1 Write `coding-loop/FR-228/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/state_test.exs` over the shipped table and a fixture skill text; red on the base, where no table exists. Then add `priv/state_classes.tsv`, `Lagrange.Loop.State` and `state classes|check`. Verify S1 to S3. Oracle: a check that reads only the table's own rows passes S1 and fails S2; one that ignores the home passes S2 and fails S3.
  Fault-injection: the check does not compare the skill's writers with the table.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/state_test.exs`.
  Blocked: needs `hand-the-orchestrator-to-a-fresh-session` on the tree for the ledger kinds.

## 2. The decision schema

- [ ] 2.1 Read the ledger's limit on a `data` map once it is on the tree and renumber the bounds of `coding-loop/FR-229` if they do not fit. Write `coding-loop/FR-229/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/decision_schema_test.exs`; red on the base. Then add the schema and the refusals to `ledger put`, the reversal mark in `brief` and the `undo: none` listing. Verify S1 to S3 and that `coding-loop/FR-196/S7` still passes. Oracle: accepting any evidence string passes S1 and fails S2; editing the reversed decision to mark it passes S3's mark and fails its unchanged assertion.
  Fault-injection: `ledger put` accepts a free-text evidence entry.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/decision_schema_test.exs`.
  Blocked: needs `hand-the-orchestrator-to-a-fresh-session` on the tree.

## 3. The views

- [ ] 3.1 Write `coding-loop/FR-230/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/views_test.exs` over a fixture ledger; red on the base. Then add `Lagrange.Loop.Views`, `view decisions|queue` and `view --check`. Verify S1 and S2. Oracle: a render that includes the current time passes S2 and fails S1's byte equality; a check that rewrites the file fails S2's unchanged assertion.
  Fault-injection: the render adds the render time to the header.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/views_test.exs`.
  Blocked: needs 2.1.
- [ ] 3.2 Write `coding-loop/FR-230/S3` first as a source test in the same file, then update the orchestrator skill to read the brief and to name the view commands. Verify S3 and `coding-loop/FR-120` to `FR-121` tests. Oracle: a skill line that reads `decisions.tsv` fails S3.
  Fault-injection: the skill text reads the default view path.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/views_test.exs`.

## 4. Memory

- [ ] 4.1 Write `coding-loop/FR-231/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/state_memory_test.exs` over a fixture directory; red on the base. Then add `Lagrange.Loop.State.Memory` and `state memory --dir`, reading front matter only, and the skill sentence. Verify S1 and S2. Oracle: reading whole bodies to classify passes S1 and fails S2.
  Fault-injection: the command reads whole files.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/state_memory_test.exs`.

## 5. The import

- [ ] 5.1 Write `coding-loop/FR-232/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/import_decisions_test.exs` over a fixture file; red on the base. Then add `Lagrange.Loop.State.Import` and `import decisions PATH`. Verify S1 to S3. Oracle: keying rows by line number passes S1 and fails S2 after a row is inserted; editing the source passes S1's counts and fails its byte-equality.
  Fault-injection: rows are keyed by position, not by hash.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/import_decisions_test.exs`.
  Blocked: needs 2.1.
- [ ] 5.2 With a yes from the person, run `import decisions` over `~/.claude/orchestrator/decisions.tsv`, read the counts, enter the open items of `merge-queue.md` with `ledger put`, and then render both views. Verify the decision count in the ledger equals the rows imported plus skipped, and `view --check` prints no drift. Oracle: the imported count plus the skipped count equals the source's row count.
  {no-behavior: a one-time migration run by a session; the importer is tested by 5.1}

## 6. Gates

- [ ] 6.1 Run `mix gatehouse.openspec.id_next coding-loop --peek` and confirm `coding-loop/FR-228` to `FR-232` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-orchestration-state-in-one-store --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
