## Context

Gatehouse keeps two records of a passing gate (read at `56e74905a`):

- `_build/<gate>.passed`, per worktree. `Gatehouse.Gates.record_commit/3`
  (`packages/gatehouse/lib/gatehouse/gates.ex:1352-1361`) appends `gate<TAB>commit<TAB>tree` when HEAD is
  clean; `passed?/3` (`packages/gatehouse/lib/gatehouse/gates.ex:1378-1387`) matches the commit, not the
  tree. `run_with_ledger/3` (`packages/gatehouse/lib/gatehouse/gates.ex:1408-1444`) appends
  `name<TAB>tree<TAB>inputs<TAB>warning` rows to the same file and reads
  them to skip a step "passed earlier on this tree".
- `gatehouse/verdicts.jsonl` in the common git directory
  (`Gatehouse.Verdicts`, `packages/gatehouse/lib/gatehouse/verdicts.ex:1-15`), keyed by tree, holding the
  `precommit`, `handback` and `openspec.check` rows. Every worktree reads
  it.

A third store, `Gatehouse.StepKey` (`step_key.ex:1-12`), already holds
per-step passes by input key across worktrees; today it covers only
steps with `paths:` or `reads:`.

The push hook asks `mix gatehouse.passed prepush <sha>`, which reads the
per-worktree ledger. A product records into it by ending its alias with
`gatehouse.passed.record prepush` (`Gatehouse.GateAlias`,
`priv/mix/gate_alias.exs`; RESHER `mix.exs` line 280). A pass from the loop
host reaches it through `Gatehouse.PassImport` (`pass_import.ex`), which
`Gatehouse.Handback.Host.import_pass/5` calls over ssh
(`handback/host.ex:106-129`) with the records patch of
`coding-loop/FR-389`.

After `give-every-repository-one-gate-ladder-and-lane-worker`, every
repository runs its rungs as `mix gatehouse.run RUNG`, and after
`declare-gatehouse-settings-in-one-schema` every run has a settings
fingerprint (`gates/FR-040`). This change puts the two together: the
runner writes the verdict, keyed by tree, fingerprint and rung, into the
store every worktree already shares.

## Goals / Non-Goals

**Goals:** one record of a rung's verdict; the runner as its only writer;
a trunk push accepted on a pass from any worktree or, after a sync, any
seat; a pass under other settings not counted.

**Non-Goals:** the step key's definition; rung properties; where a heavy
run executes; a verdict service (proposal.md, Non-Goals).

## Decisions

### D1. Rung rows join `verdicts.jsonl`; `gate` holds the rung name

The existing row already has `tree`, `gate`, `status`, `commit`, `at`
and `failed`. A rung row adds `settings` and `seat` and keeps `gate` for
the rung name, so `precommit` rows written today by
`record_tree_pass/2` are rung rows once they carry the fingerprint, and
`Gatehouse.Verdicts.fetch/3` callers keep working. A row with no
`settings` field (written before this change) matches no fingerprint and
so never counts as a rung pass.

Alternative: a new `rungs.jsonl`. Rejected: two stores again, and the
`precommit` row would have to be written twice.

### D2. Lookup key is (tree, settings, gate); last row wins

`Gatehouse.Verdicts.lookup(root, tree, settings, gate)` scans the file
backwards and returns the first match. The file grows by one row per run;
at 200 runs a day and about 400 bytes a row it reaches 30 MB in a year.
No compaction exists, so the scan is
bounded instead: the lookup reads the last 4 MB, and a miss beyond it is a
miss (design risk R2). Compaction is a follow-up, not part of this change.

### D3. A fingerprint mismatch names the difference

The settings fingerprint of `gates/FR-040` is a digest; to name what
differs, the row also stores the `verdict: true` settings themselves as
`settings_values`. `mix gatehouse.passed` compares the stored values with
the current ones and prints each key that differs. The digest stays the
key so a lookup does not compare maps.

### D4. The runner records in one place

`Mix.Tasks.Gatehouse.Run` calls `Gatehouse.Verdicts.record_rung/3` in an
`after`-style wrapper around the rung, so a step that raises still writes
a `failed` row. The judged tree is the one `run_with_ledger/3` already
hashes (`tree_hash/1`, or `--tree`); a dirty worktree without `--tree`
hashes a tree no commit has, so no row is written and the output says so.
`record_commit/3`, `ledger/2` and `passed?/3` are deleted.

Enforcement: `Gatehouse.Verdicts.record_rung/3` is the only caller of
`record/2` with a rung `gate`; a test in task 1.1 greps the package for
other writers (`gates/FR-048/S1`), and the alias finding of D6 catches a
product-side recorder.

### D5. Sync appends rows; a records patch is committed first

`mix gatehouse.verdicts.sync --from SEAT` reads the seat's
`verdicts.jsonl` with `ssh HOST cat PATH`, using the host and checkout
path of the seat file (`gates/FR-042`). For each row not yet present
(by `tree`, `settings`, `gate`, `at`):

1. a row naming a records patch runs the path check moved from
   `PassImport.check_paths/2` into `Gatehouse.RecordsPatch`, then the
   commit of that patch alone on the row's commit, exactly as
   `PassImport` does now (`Records-For:` trailer); the appended row names
   the records commit and its tree;
2. a row whose tree `git cat-file -e` does not find locally is skipped and
   counted;
3. the row is appended with `synced_from: SEAT`.

`Handback.Host.import_pass/5` calls the sync for the one commit it waits
on instead of `PassImport.import_pass/5`. Exit 75 on ssh failure keeps the
hand-back's `:pending` path.

Alternative: rsync the whole file. Rejected: a host row for a tree this
checkout lacks is noise, and the patch check must run per row.

### D6. One store; the step skip moves to the step key store

The per-step "passed earlier on this tree" rows of `run_with_ledger/3` go.
`rebuild-the-gates-on-one-check-kernel` gives every step declared inputs
(`gates/FR-030`), so `Gatehouse.StepKey` keys every step and the
"on their inputs" skip covers what the tree skip did: a step whose
inputs did not change between two trees is skipped on either. The
function becomes `run_with_keys/2`.

`mix gatehouse.githooks --check` gains a finding for an alias step
`gatehouse.passed.record`; the old `Gatehouse.AliasFinding` warning
(which asked for that step) is deleted with `GateAlias`.

## Reuse record

- `Gatehouse.Verdicts.path/1`, `record/2`, `fetch/3`: reused; the row
  shape grows.
- `Gatehouse.StepKey`: reused as the only per-step store.
- `PassImport.check_paths/2` and its commit of the patch: moved into
  `Gatehouse.RecordsPatch`, not rewritten.
- `Handback.Host.ssh/3` and its runner seam: reused by the sync.
- The settings fingerprint: from `gates/FR-040`, not recomputed here.
- Searched for an existing sync of the verdict store: none
  (`grep -rn verdicts.jsonl packages/` names only `Verdicts`).

## Risks / Trade-offs

- R1. Every product's first push after the pin bump finds no rung row and
  must rerun `mix gatehouse.run prepush`. Mitigation: the miss names the
  command; the CHANGELOG `Breaking` entry says so.
- R2. A bounded tail scan can miss an old pass. Acceptable: a pass older
  than the last 4 MB of runs (about 10000 rows) is not one a push waits
  on.
- R3. A settings change that is `verdict: true` invalidates every pass.
  That is the point; the miss names the setting.
- R4. Concurrent appends from two worktrees. `record/2` already writes one
  line per `File.write!(..., [:append])`, which is atomic for lines under
  `PIPE_BUF` on a local disk; a row stays under 4096 bytes because
  `failed` keeps only the first finding of each step.

## Migration Plan

1. Land behind the ladder and seat changes.
2. Products drop `gatehouse.passed.record` from their aliases;
   `--check` names any that remain.
3. Old `_build/*.passed` files are left on disk and ignored; `mix clean`
   removes them.
4. Rollback: revert the change; the next run writes the old ledger again.

## Forward review

### Related changes

`mix gatehouse.openspec.related "recorded pass verdict tree ledger push
hook import"`: `testing/FR-940` (the hook query stays, its store changes),
`testing/FR-1113` (the `precommit` row becomes a rung row),
`testing/FR-1186` and `testing/FR-1187` (the step key store, reused),
`testing/FR-1033` (the verdict store, extended),
`coding-loop/FR-389` (the records patch, moved),
`tie-a-recorded-test-pass-to-the-lane-environment` (`testing/FR-1179`,
the environment in a test pass key; orthogonal, its test pass store is
not this store), `import-a-pass-from-its-seat-and-find-the-agent-cli`
(`testing/FR-1285`, approved and not started; its import half is
replaced by `gates/FR-050`, its agent CLI half is untouched).
Superseded, named only: task 3.4 of
`derive-gate-records-on-the-proven-tree`, the recorded-pass rule of
`make-the-gates-agree`, the record of
`skip-a-precommit-the-tree-already-passed`.

### Options

One-way door for the row shape: rows written now are read by every later
version. Kept small: `settings`, `settings_values`, `seat`,
`synced_from` are added fields, and an unknown field is ignored.

### Load and time budget

Recording: one append per rung run, under 5 ms. Lookup: a tail read of at
most 4 MB, under 50 ms on the Mac. Sync: one ssh round trip and a
`git cat-file -e` per new row. To be MEASURED in task 2.1 and recorded in
`docs/agents/measurements.md`.

### Complexity

O(rows in the tail) per lookup; O(new rows) per sync.

### Resource bounds

The store grows by one row per run; the tail bound caps lookup cost.
No process or port is added.

### Recursion and re-entry

The sync can commit a records patch; that commit runs the pre-commit hook,
which does not sync. `GATEHOUSE_IN_HOOK` is set around the commit so the
hook runs no nested gate (task 3.1 checks it).

### Failure and degraded mode

Unreadable store: `mix gatehouse.passed` exits 1 naming the path, so a
push refuses rather than passes. Unreachable seat: sync exits 75, the
hand-back stays pending. A corrupt line is skipped and counted.

### Security and tenancy

The sync reads a file over the ssh the hand-back already uses, from the
host the seat file names, never from a row. A records patch is applied
only after its path check. No tenant data.

### Public interface

New: `mix gatehouse.verdicts.sync`, the rung row fields, the alias
finding. Changed: `mix gatehouse.passed` reads the store. Removed:
`mix gatehouse.passed.record`, `mix gatehouse.passed.import`,
`Gatehouse.PassImport`, `Gatehouse.GateAlias`, `Gatehouse.AliasFinding`,
`_build/*.passed`.

### Observability

Each rung row is the record; `mix gatehouse.config --explain` (from
`gates/FR-038`) and the miss message name the fingerprint's settings.
The sync prints appended, skipped and refused counts.

### Second and third step

Compaction of the store; the land rung reading the same rows; a host
dashboard reading the store instead of the hand-back log.

### Grounding

- `packages/gatehouse/lib/gatehouse/gates.ex:1160-1173`, `:1204-1213`,
  `:1230-1242`, `:1260-1303`.
- `packages/gatehouse/lib/gatehouse/verdicts.ex:1-45`;
  `step_key.ex:1-12`; `pass_import.ex:1-28`, `:95-125`;
  `alias_finding.ex:20`; `priv/mix/gate_alias.exs`.
- `packages/gatehouse/lib/gatehouse/handback/host.ex:106-129`.
- `packages/gatehouse/priv/githooks/pre-push:28-33`.
- RESHER `mix.exs` line 280.
- Review findings closed: gates review F13 and change 7.
