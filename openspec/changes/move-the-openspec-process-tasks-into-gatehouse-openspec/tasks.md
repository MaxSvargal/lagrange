## 1. Checks

- [x] 1.1 Port `apps/axonn/dev/mix_tasks/openspec_check/consumers.ex` to `Gatehouse.OpenSpec.Consumers` with the `consumer_roots:` setting and the root from settings; port its test from axonn's `test/promoted/extract_platform_features_from_products/consumers_check_test.exs` to `packages/gatehouse_openspec/test/gatehouse/open_spec/consumers_test.exs`, opening with `# protects: verification/FR-058`; verify `verification/FR-058/S1` to `S4`. Planned fault: accept a section with no `Escape hatch:` line; S2 must fail.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/consumers.ex -- the missing `Escape hatch:` condition replaced by `false`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/consumers_test.exs:48 -- "one consumer, a first consumer that does not exist, or no escape hatch fails"
- [x] 1.2 Run the consumers check over Lagrange's open drafts and fix each draft it names, then add it to `Gatehouse.OpenSpec.checks/0` and `ops/lib/gates.ex` `list(:openspec_check)`; verify `mix gatehouse.openspec.check` passes.
  {no-behavior: wires the check 1.1 grades into the lists; the one failing draft, scan-the-repository-once-per-gate-run, now names two consumers; the consumers check passes, and the package check fails only on the SpecRefs finding main already has and on the strays SCR-001 settles}
- [x] 1.3 Port `openspec_check/change_files.ex` to `Gatehouse.OpenSpec.ChangeFiles` with the `change_files:` setting and the `proposed` and `scr` defaults; test in `test/gatehouse/open_spec/change_files_test.exs` with `# protects: verification/FR-1070`; verify `verification/FR-1070/S1` to `S3`. Planned fault: read archived changes too; a fixture archive holding a `.log` must stay unreported.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/change_files.ex -- iterated `["archive" | entries]` so archived changes are read
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/change_files_test.exs:46 -- "an archived change is not read"
- [x] 1.4 Add `ChangeFiles` to the check list and the Lagrange gate list; verify `mix gatehouse.openspec.check` passes over Lagrange's open changes.
  Fault-injection: openspec/changes/state-the-public-surface/notes.log -- a stray file in an open change, on a copy with `patches/scr-001-settings.patch` applied
  Caught-by: ops/lib/gates.ex:136 -- the `change files` step returns an error naming `notes.log` (SCR-001; it blocks once the orchestrator applies the settings patch)
- [x] 1.5 Resolve a relative consumer root against the main checkout, and report a root not on disk as `not checked: <root>`, so a lane's verdict matches the main checkout's (SCR-001 revised); verify `verification/FR-058/S4`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/consumers.ex -- `main_checkout(root)` replaced by `root`, so a lane resolves `../shop` beside itself
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/consumers_test.exs:167 -- "a linked worktree elsewhere resolves a relative root as its main checkout does"

## 2. Tasks

- [x] 2.1 Port `openspec.ash.sync.ex` to `gatehouse.openspec.ash_sync` with domains from each project app's `ash_domains`, the `ash_sync: [capabilities:, ceiling:]` setting and no product name; port axonn's `openspec_ash_sync_test.exs` onto a fixture project in `test/gatehouse/open_spec/ash_sync_test.exs` with `# protects: verification/FR-074, verification/FR-1069`; verify `verification/FR-074/S1` to `S3` and `verification/FR-1069/S1` and `S2`. Planned fault: drop the kebab-case step so `SalesOrders` maps to `salesorders`; S1 must fail.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_sync.ex -- kebab-casing replaced by `String.downcase/1`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_sync_test.exs:118 -- "a domain's capability comes from its name in kebab case, or from the setting"
- [x] 2.2 Run `gatehouse.openspec.ash_sync` in Lagrange with `--write`, hand the diff under `openspec/specs/` to a person to commit, then add `--check` to Lagrange's `list(:openspec_check)`; verify `verification/FR-1069/S3`.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/tenancy/export_download.ex -- the `record` action's description shortened, so the DSL and openspec/specs/tenancy/contract.md disagree
  Caught-by: ops/lib/gates.ex:266 -- the `ash sync` step of `mix openspec.check` raises "derived zone(s) are stale: openspec/specs/tenancy/contract.md" (SCR-002: S3 is graded by this step)
- [x] 2.3 Port `openspec.evidence.ex` to `gatehouse.openspec.evidence` and add the unresolved `Evidence:` link rule; port axonn's `openspec_evidence_test.exs` to `test/gatehouse/open_spec/evidence_test.exs` with `# protects: verification/FR-1071`; verify `verification/FR-1071/S1` to `S3`. Planned fault: move a paragraph that holds `SHALL`; a fixture with a dated normative paragraph must keep it.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/evidence.ex -- dropped the `not Regex.match?(@normative, para)` condition
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/evidence_test.exs:67 -- "a dated paragraph no archived delta holds is left and named"
- [x] 2.4 Port `openspec.hygiene.ex` to `gatehouse.openspec.hygiene` without the "Split from" preamble rule; port axonn's `openspec_hygiene_test.exs` to `test/gatehouse/open_spec/hygiene_test.exs` with `# protects: verification/FR-1072`; verify `verification/FR-1072/S1` to `S3`. Planned fault: number a new scenario from the count of headings rather than the highest anchor; a fixture anchored `S1`, `S3` must get `S4`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/hygiene.ex -- the next anchor numbered from `length(taken) + 1`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/hygiene_test.exs:34 -- "an unanchored scenario takes the next number after the highest anchor, and no other line changes"
- [x] 2.5 Port `openspec.archive.ready.ex` to `gatehouse.openspec.archive_ready`, with the `schema: axonn` branch replaced by the schema's `tasks` artifact, the fault count by `TaskLedger`, and `--verify` by the `archive_ready: [verify:]` setting; port axonn's `openspec_archive_ready_test.exs` to `test/gatehouse/open_spec/archive_ready_test.exs` with `# protects: verification/FR-1073`; verify `verification/FR-1073/S1` to `S3`. Planned fault: skip the provider lookup; S2 must fail.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_ready.ex -- the provider lookup replaced by `[]`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/archive_ready_test.exs:59 -- "a modified title another unarchived change adds names that change to archive first"
- [x] 2.6 Port `openspec.scenario.skeleton.ex` to `gatehouse.openspec.scenario_skeleton` over `Gatehouse.OpenSpec.Show` and the settings root; port axonn's `scenario_skeleton_test.exs` to `test/gatehouse/open_spec/scenario_skeleton_test.exs` with `# protects: testing/FR-018`; verify `testing/FR-018/S1` and `S2` over a fixture spec. Planned fault: print a skeleton whose body passes; S1 must fail.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/scenario_skeleton.ex -- the skeleton body's `flunk` replaced by `:ok`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/scenario_skeleton_test.exs:44 -- "the skeleton is keyed to the scenario, named by its title, and fails unchanged"
- [x] 2.7 Point `docs/agents/testing-evidence.md` at the package task in place of axonn's; verify `mix gatehouse.doc_rules`.
  {no-behavior: four doc lines now name the package tasks}

## 3. Ledger

- [x] 3.1 Add the note shape and the `{no-behavior: <reason>}` opt-out to `Gatehouse.OpenSpec.TaskLedger`, porting the recogniser cases of axonn's `mutants.check` self-test as unit tests in `test/gatehouse/open_spec/task_ledger_test.exs` with `# protects: verification/FR-1074`; verify `verification/FR-1074/S1` to `S3`. Planned fault: accept a marker that does not close on its line; a fixture splitting it over two lines must be refused.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex -- `@opt_out` no longer requires the closing brace
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/task_ledger_test.exs:241 -- "an opt-out that does not close on its line is refused"

## 4. Gates

- [x] 4.1 Run `openspec validate move-the-openspec-process-tasks-into-gatehouse-openspec --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `mix precommit`; verify all pass, and that `packages/gatehouse_openspec/lib` holds no `axonn` word.
  {no-behavior: runs the gates; strict validation and ids pass, `mix openspec.check` passes with change files and ash sync reporting, and the package lib names no product}
