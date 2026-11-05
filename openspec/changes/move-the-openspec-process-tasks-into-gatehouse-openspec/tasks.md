## 1. Checks

- [ ] 1.1 Port `apps/axonn/dev/mix_tasks/openspec_check/consumers.ex` to `Gatehouse.OpenSpec.Consumers` with the `consumer_roots:` setting and the root from settings; port its test from axonn's `test/promoted/extract_platform_features_from_products/consumers_check_test.exs` to `packages/gatehouse_openspec/test/gatehouse/open_spec/consumers_test.exs`, opening with `# protects: verification/FR-058`; verify `verification/FR-058/S1` to `S4`. Planned fault: accept a section with no `Escape hatch:` line; S2 must fail.
- [ ] 1.2 Run the consumers check over Lagrange's open drafts and fix each draft it names, then add it to `Gatehouse.OpenSpec.checks/0` and `ops/lib/gates.ex` `list(:openspec_check)`; verify `mix gatehouse.openspec.check` passes.
- [ ] 1.3 Port `openspec_check/change_files.ex` to `Gatehouse.OpenSpec.ChangeFiles` with the `change_files:` setting and the `proposed` and `scr` defaults; test in `test/gatehouse/open_spec/change_files_test.exs` with `# protects: verification/FR-1070`; verify `verification/FR-1070/S1` to `S3`. Planned fault: read archived changes too; a fixture archive holding a `.log` must stay unreported.
- [ ] 1.4 Add `ChangeFiles` to the check list and the Lagrange gate list; verify `mix gatehouse.openspec.check` passes over Lagrange's open changes.

## 2. Tasks

- [ ] 2.1 Port `openspec.ash.sync.ex` to `gatehouse.openspec.ash_sync` with domains from each project app's `ash_domains`, the `ash_sync: [capabilities:, ceiling:]` setting and no product name; port axonn's `openspec_ash_sync_test.exs` onto a fixture project in `test/gatehouse/open_spec/ash_sync_test.exs` with `# protects: verification/FR-074, verification/FR-1069`; verify `verification/FR-074/S1` to `S3` and `verification/FR-1069/S1` and `S2`. Planned fault: drop the kebab-case step so `SalesOrders` maps to `salesorders`; S1 must fail.
- [ ] 2.2 Run `gatehouse.openspec.ash_sync` in Lagrange with `--write`, hand the diff under `openspec/specs/` to a person to commit, then add `--check` to Lagrange's `list(:openspec_check)`; verify `verification/FR-1069/S3`.
- [ ] 2.3 Port `openspec.evidence.ex` to `gatehouse.openspec.evidence` and add the unresolved `Evidence:` link rule; port axonn's `openspec_evidence_test.exs` to `test/gatehouse/open_spec/evidence_test.exs` with `# protects: verification/FR-1071`; verify `verification/FR-1071/S1` to `S3`. Planned fault: move a paragraph that holds `SHALL`; a fixture with a dated normative paragraph must keep it.
- [ ] 2.4 Port `openspec.hygiene.ex` to `gatehouse.openspec.hygiene` without the "Split from" preamble rule; port axonn's `openspec_hygiene_test.exs` to `test/gatehouse/open_spec/hygiene_test.exs` with `# protects: verification/FR-1072`; verify `verification/FR-1072/S1` to `S3`. Planned fault: number a new scenario from the count of headings rather than the highest anchor; a fixture anchored `S1`, `S3` must get `S4`.
- [ ] 2.5 Port `openspec.archive.ready.ex` to `gatehouse.openspec.archive_ready`, with the `schema: axonn` branch replaced by the schema's `tasks` artifact, the fault count by `TaskLedger`, and `--verify` by the `archive_ready: [verify:]` setting; port axonn's `openspec_archive_ready_test.exs` to `test/gatehouse/open_spec/archive_ready_test.exs` with `# protects: verification/FR-1073`; verify `verification/FR-1073/S1` to `S3`. Planned fault: skip the provider lookup; S2 must fail.
- [ ] 2.6 Port `openspec.scenario.skeleton.ex` to `gatehouse.openspec.scenario_skeleton` over `Gatehouse.OpenSpec.Show` and the settings root; port axonn's `scenario_skeleton_test.exs` to `test/gatehouse/open_spec/scenario_skeleton_test.exs` with `# protects: testing/FR-018`; verify `testing/FR-018/S1` and `S2` over a fixture spec. Planned fault: print a skeleton whose body passes; S1 must fail.
- [ ] 2.7 Point `docs/agents/testing-evidence.md` at the package task in place of axonn's; verify `mix gatehouse.doc_rules`.

## 3. Ledger

- [ ] 3.1 Add the note shape and the `{no-behavior: <reason>}` opt-out to `Gatehouse.OpenSpec.TaskLedger`, porting the recogniser cases of axonn's `mutants.check` self-test as unit tests in `test/gatehouse/open_spec/task_ledger_test.exs` with `# protects: verification/FR-1074`; verify `verification/FR-1074/S1` to `S3`. Planned fault: accept a marker that does not close on its line; a fixture splitting it over two lines must be refused.

## 4. Gates

- [ ] 4.1 Run `openspec validate move-the-openspec-process-tasks-into-gatehouse-openspec --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `mix precommit`; verify all pass, and that `packages/gatehouse_openspec/lib` holds no `axonn` word.
