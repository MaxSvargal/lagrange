## 1. The classes

- [x] 1.1 Write `coding-loop/FR-228/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/state_test.exs` over the shipped table and a fixture skill text; red on the base, where no table exists. Then add `priv/state_classes.tsv`, `Lagrange.Loop.State` and `state classes|check`. Verify S1 to S3. Oracle: a check that reads only the table's own rows passes S1 and fails S2; one that ignores the home passes S2 and fails S3.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/state.ex -- the check drops the writers the skill names
  Caught-by: packages/lagrange_loop/test/lagrange/loop/state_test.exs:42 -- "a writer with no class is named" (S2)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/state.ex -- the check ignores a run row's home
  Caught-by: packages/lagrange_loop/test/lagrange/loop/state_test.exs:56 -- "run state outside the store is refused" (S3)

## 2. The decision schema

- [x] 2.1 Read the ledger's limit on a `data` map once it is on the tree and renumber the bounds of `coding-loop/FR-229` if they do not fit. Write `coding-loop/FR-229/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/decision_schema_test.exs`; red on the base. Then add the schema and the refusals to `ledger put`, the reversal mark in `brief` and the `undo: none` listing. Verify S1 to S3 and that `coding-loop/FR-196/S7` still passes. Oracle: accepting any evidence string passes S1 and fails S2; editing the reversed decision to mark it passes S3's mark and fails its unchanged assertion.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/decision.ex -- every evidence string counts as a reference
  Caught-by: packages/lagrange_loop/test/lagrange/loop/decision_schema_test.exs:45 -- "a missing field is named" (coding-loop/FR-229/S2)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex -- `put` skips the decision schema
  Caught-by: packages/lagrange_loop/test/lagrange/loop/decision_schema_test.exs:45 -- "a missing field is named" (coding-loop/FR-229/S2)

## 3. The views

- [x] 3.1 Write `coding-loop/FR-230/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/views_test.exs` over a fixture ledger; red on the base. Then add `Lagrange.Loop.Views`, `view decisions|queue` and `view --check`. Verify S1 and S2. Oracle: a render that includes the current time passes S2 and fails S1's byte equality; a check that rewrites the file fails S2's unchanged assertion.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/views.ex -- the header holds the render time
  Caught-by: packages/lagrange_loop/test/lagrange/loop/views_test.exs:38 -- "a render is stable" (coding-loop/FR-230/S1)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/views.ex -- the check rewrites a drifted file
  Caught-by: packages/lagrange_loop/test/lagrange/loop/views_test.exs:60 -- "a hand edit is detected, not absorbed" (coding-loop/FR-230/S2)
- [x] 3.2 Write `coding-loop/FR-230/S3` first as a source test in the same file, then update the orchestrator skill to read the brief and to name the view commands. Verify S3 and `coding-loop/FR-120` to `FR-121` tests. Oracle: a skill line that reads `decisions.tsv` fails S3.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/handoff.md -- the skill reads the default decisions view
  Caught-by: packages/lagrange_loop/test/lagrange/loop/views_test.exs:86 -- "no reader takes a view as input" (coding-loop/FR-230/S3)

## 4. Memory

- [x] 4.1 Write `coding-loop/FR-231/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/state_memory_test.exs` over a fixture directory; red on the base. Then add `Lagrange.Loop.State.Memory` and `state memory --dir`, reading front matter only, and the skill sentence. Verify S1 and S2. Oracle: reading whole bodies to classify passes S1 and fails S2.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/state/memory.ex -- the type is read from the whole file
  Caught-by: packages/lagrange_loop/test/lagrange/loop/state_memory_test.exs:68 -- "nothing but the front matter is read" (coding-loop/FR-231/S2)

## 5. The import

- [x] 5.1 Write `coding-loop/FR-232/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/import_decisions_test.exs` over a fixture file; red on the base. Then add `Lagrange.Loop.State.Import` and `import decisions PATH`. Verify S1 to S3. Oracle: keying rows by line number passes S1 and fails S2 after a row is inserted; editing the source passes S1's counts and fails its byte-equality.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/state/import.ex -- rows are keyed by position, not by hash
  Caught-by: packages/lagrange_loop/test/lagrange/loop/import_decisions_test.exs:62 -- "a second import adds nothing" (coding-loop/FR-232/S2)
- [ ] 5.2 With a yes from the person, run `import decisions` over `~/.claude/orchestrator/decisions.tsv`, read the counts, enter the open items of `merge-queue.md` with `ledger put`, and then render both views. Verify the decision count in the ledger equals the rows imported plus skipped, and `view --check` prints no drift. Oracle: the imported count plus the skipped count equals the source's row count.
  {no-behavior: a one-time migration run by a session; the importer is tested by 5.1}

## 6. Gates

- [x] 6.1 Run `mix gatehouse.openspec.id_next coding-loop --peek` and confirm `coding-loop/FR-228` to `FR-232` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-orchestration-state-in-one-store --strict`. Verify each exits 0.
  `id_next coding-loop --peek` gives `coding-loop/FR-724`; `FR-228` to `FR-232` are this change's alone (id collisions: 0). `mix precommit` passed at the 8.5 commit; `mix openspec.check`, `mix gatehouse.stores --check` and the strict validation exit 0. `task_commit` now reads this marker on a note line (`packages/gatehouse_openspec/test/task_commit_test.exs:430`).
  {no-behavior: gate runs; no logic}

## 7. Standing entries and holds (amendment 2026-11-18)

- [ ] 7.1 Write `coding-loop/FR-546/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/standing_test.exs`, with fixture configs, an injected clock and ledger rows; red while `Lagrange.Loop.Config` rejects `standing:`. Then add `standing:` to `Lagrange.Loop.Config` (entry shape, unique ids), `Lagrange.Loop.Standing` (active and expired entries, and the registry contribution of each entry as `standing/<id>` through the rule interface of `declare-every-rule-in-one-registry`), the citation test in `Lagrange.Loop.Store.LedgerRule`, and the once-a-day expiry item in `Lagrange.Loop.Watch` (design D7). Verify S1 to S4 and `coding-loop/FR-229`'s tests. Fault-injection plan: compare the expiry with today instead of the decision's date; S3 passes a back-dated decision and fails. Second: open the item on every tick; S4 fails on the count. Oracle: a validator that requires only `id` and `grants` passes S2 and fails S1. {after: 2.1} {tokens: 30000}
- [x] 7.2 Write `coding-loop/FR-547/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/orchestrator_hold_test.exs`, with store rows and an injected clock; red while `pause` takes no `--change` or `--lifts`. Then add `--change NAME --lifts COND` to `pause` in `Mix.Tasks.Lagrange.Loop`, the four lift forms, the lift pass in `Lagrange.Loop.Watch` (archived change, ledger `lane` entry in `handed_back`, passed time), and the hold lines in `Lagrange.Loop.Status` (design D8). Verify S1 to S3 and the existing `priority_hold_test.exs` and `watch_finished_test.exs`. Fault-injection plan: lift a `person:` hold on any tick; S2 fails. Second: accept free text as a lift; S1 fails. Oracle: a watch that lifts nothing passes S1 and S3 and fails S2. {after: none} {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/hold_lift.ex -- a `person:` hold is lifted on any tick
  Caught-by: packages/lagrange_loop/test/lagrange/loop/orchestrator_hold_test.exs:56 -- "the watch lifts a met condition" (coding-loop/FR-547/S2)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/hold_lift.ex -- free text is accepted as a lift
  Caught-by: packages/lagrange_loop/test/lagrange/loop/orchestrator_hold_test.exs:38 -- "a hold needs a lift the loop understands" (coding-loop/FR-547/S1)
- [x] 7.3 Write `coding-loop/FR-547/S4` first as a source test in `packages/lagrange_loop/test/lagrange/loop/orchestrator_hold_test.exs`; red while `references/holds.md` keeps the register outside the repository. Then rewrite rule 1 and rule 7 of `lagrange-orchestrator/references/holds.md` and the matching `SKILL.md` lines to place holds with `pause --change NAME --lifts COND` and claims with `claim` and `release`, and add the two class rows (`standing` entries as `truth` in `.gatehouse.exs`, holds and claims as `run` in the loop store) to `priv/state_classes.tsv`. Verify S4, `coding-loop/FR-228`'s tests and `test/claude_plugin_test.exs`. Fault-injection plan: keep the "outside the repository" sentence; S4 fails. Oracle: a skill that names `pause --change` but still says to keep a register file passes the first THEN clause and fails the second. {after: 7.2, 1.1} {tokens: 15000}
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/holds.md -- the "outside the repository" register sentence is kept
  Caught-by: packages/lagrange_loop/test/lagrange/loop/orchestrator_hold_test.exs:94 -- "the skill keeps no holds file" (coding-loop/FR-547/S4)
- [x] 7.4 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate keep-orchestration-state-in-one-store --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {after: 7.3} {tokens: 8000}

## 8. Agent stores (amendment 2026-11-21)

- [x] 8.1 Write `coding-loop/FR-705/S1` to `S3` first in `packages/gatehouse/test/gatehouse/stores_test.exs`, with a fixture package and a scratch repository; red while `Gatehouse.Store` does not exist. Then add `Gatehouse.Store` (rows, the six classes, contributions through `extensions:` and `stores:`, duplicate ids refused by the register itself, naming both contributors), `mix gatehouse.stores [--check] [--json]`, the loop package's contribution from `priv/state_classes.tsv`, and make `state classes|check` read the register (design D9). Verify S1 to S3 and `coding-loop/FR-228`'s tests. Fault-injection plan: match writers by module name only; S2 passes a path literal in an unregistered module and fails. Second: skip the git check for `local` rows; S3 fails. Oracle: a register that lists rows but never compares writers passes S1 and fails S2. {after: 1.1} {tokens: 40000}
  Fault-injection: packages/gatehouse/lib/gatehouse/store.ex -- a writer counts as registered when a row names its module
  Caught-by: packages/gatehouse/test/gatehouse/stores_test.exs:40 -- "a package module writing an unregistered path is named, and a row clears it" (coding-loop/FR-705/S2)
  Fault-injection: packages/gatehouse/lib/gatehouse/store.ex -- the git check skips `local` rows
  Caught-by: packages/gatehouse/test/gatehouse/stores_test.exs:51 -- "a local path git tracks is refused, naming the row and the file" (coding-loop/FR-705/S3)
- [x] 8.2 Write `coding-loop/FR-706/S1` and `S2` first in `packages/gatehouse/test/gatehouse/stores_test.exs`; red while schemas map no identity fields. Then add the identity map to every shipped row's schema and the nine fields to the writers of the ledger, the event writer and `mix lagrange.lessons add` (design D10). Verify S1 and S2. Fault-injection plan: omit null fields instead of writing them; S1's join on `session` fails. Oracle: a check that counts fields but not their names passes a schema with a field twice and fails S2. {after: 8.1} {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex -- null identity fields are omitted from a ledger entry
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stores_test.exs:30 -- "a lane entry, a gate event and a lesson row of one task join on change, task and session" (coding-loop/FR-706/S1)
  Fault-injection: packages/gatehouse/lib/gatehouse/store.ex -- a schema of nine mappings passes without naming each field
  Caught-by: packages/gatehouse/test/gatehouse/stores_test.exs:81 -- "a schema that maps eight of the nine identity fields is named with the missing one" (coding-loop/FR-706/S2)
- [x] 8.3 Write `coding-loop/FR-707/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/steward_audit_test.exs`; red while `Steward.Audit` appends to its file. Then make `Lagrange.Loop.Steward.Audit` write ledger `decision` entries with `actor: steward`, add `--repo` and `--actor` and the two columns to `view decisions`, and register every `decisions.tsv` as a `view` (design D11). Verify S1, S2 and `coding-loop/FR-229`'s tests. Fault-injection plan: keep appending to the file beside the ledger; S1 fails on the file. Oracle: a view without the `repo` filter passes S1 and fails S2. {after: 8.2, 3.1} {tokens: 25000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/audit.ex -- keep appending each decision to the file beside the ledger
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_audit_test.exs:35 -- "the steward's start and result are ledger decisions of actor steward, and no file grows" (coding-loop/FR-707/S1)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/views.ex -- the view ignores the repo filter
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_audit_test.exs:82 -- "view decisions --repo holds one repository's rows with repo and actor columns" (coding-loop/FR-707/S2)
- [x] 8.4 Write `coding-loop/FR-708/S1`, `S2` and `coding-loop/FR-709/S1` first in `packages/gatehouse_openspec/test/gatehouse_openspec/change_folder_test.exs` with scratch trees; red while the check reads no entry list. Then list the declared entries in the `lagrange` schema, add the folder check and the journal header check to `mix openspec.check`, and make `mix lagrange.lessons add` write the header once (designs D12, D13). Verify S1, S2 and FR-709/S1. Fault-injection plan: refuse loose entries in every open change; S2 fails. Second: rewrite the journal with the header; FR-709/S1 fails on a lost row. Oracle: a check that ignores folders under a change passes `sort.tsv` and fails S1. {after: 8.1} {tokens: 30000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/change_folder.ex -- refuse loose entries in every open change
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/change_folder_test.exs:47 -- "an older change is listed, not failed" (coding-loop/FR-708/S2)
  Fault-injection: packages/gatehouse/lib/gatehouse/lessons.ex -- rewrite the journal with the header alone
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_lessons_header_test.exs:39 -- "a journal without its header fails, and one run of the command writes it keeping every row" (coding-loop/FR-709/S1)
- [x] 8.5 Write `coding-loop/FR-710/S1`, `FR-711/S1`, `S2` and `FR-712/S1` first in `packages/gatehouse/test/gatehouse/stores_test.exs` and `packages/lagrange_gen/test/lagrange_gen/readonly_stores_test.exs`; red while `--check` knows no `duplicate_of:` or roots. Then add `duplicate_of:` to the four tsv rows, the root and `legacy-path` checks, the `readonly:` paths in `packages/lagrange_gen/priv/base/.gatehouse.exs`, and the store commands in the orchestrator, lane protocol and reviewer skills (designs D13, D14). Verify each scenario and `coding-loop/FR-121`'s name check. Fault-injection plan: fail on a duplicate instead of warning; FR-710/S1 fails. Second: mark the lesson command's own write readonly; FR-712/S1's second step fails. Oracle: a root check that accepts any path under `$HOME` passes FR-711/S2 and fails S1. {after: 8.2, 8.4} {tokens: 35000}
  Fault-injection: packages/gatehouse/lib/gatehouse/store.ex -- every duplicate_of row fails as if it named no store
  Caught-by: packages/gatehouse/test/gatehouse/stores_test.exs:104 -- "duplicates are listed with their readers, never failed; an unknown one fails" (coding-loop/FR-710/S1)
  Fault-injection: packages/gatehouse/lib/gatehouse/store.ex -- the local roots also accept a `~/` path
  Caught-by: packages/gatehouse/test/gatehouse/stores_test.exs:116 -- "a new local file outside the root fails, naming the row and the root" (coding-loop/FR-711/S1)
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange.lessons.ex -- the command's own append is refused as a readonly write
  Caught-by: packages/lagrange_gen/test/lagrange_gen/readonly_stores_test.exs:38 -- "a direct append to the lesson journal is refused naming the command; the command appends" (coding-loop/FR-712/S1)
- [ ] 8.6 After `split-the-platform-and-product-orchestrators` lands its loop, append an `## Amendment` to its proposal that replaces its per-kind `decisions.tsv` with ledger `decision` entries filtered by `repo` and `actor` (`coding-loop/FR-707`). Verify: `openspec validate split-the-platform-and-product-orchestrators --strict` and `mix openspec.check` pass. {no-behavior: amendment text} {after: 8.3} {tokens: 8000}
- [x] 8.7 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `mix gatehouse.stores --check` and `openspec validate keep-orchestration-state-in-one-store --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {after: 8.5, 8.6} {tokens: 8000}
