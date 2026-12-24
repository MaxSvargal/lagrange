## 1. Verbs (target: every bridge queue verb has a land task)

- [ ] 1.1 Write first `packages/gatehouse_openspec/test/gatehouse/open_spec/land_queue_verbs_test.exs` for `coding-loop/FR-962/S1` to `S3` over a fixture repository and the queue under its common git directory, with the train's approvals and rehearsal stubbed as in `land_train_rehearsal_set_test.exs` of `keep-one-train-in-flight`; red on the base, whose `enqueue` takes no such options. Then add the entry fields, `supersede` and `priority` to `Gatehouse.OpenSpec.Land` and `mix gatehouse.land` (design D1, D2). Verify `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/land_queue_verbs_test.exs` passes. {tokens: 40000} {tier: standard}
  Fault-injection plan: packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex -- supersede appends the new entry at the end
  Caught-by plan: packages/gatehouse_openspec/test/gatehouse/open_spec/land_queue_verbs_test.exs -- "supersede keeps the place"
  Fault-injection plan: packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex -- store `--approve` and never pass it to the train
  Caught-by plan: packages/gatehouse_openspec/test/gatehouse/open_spec/land_queue_verbs_test.exs -- "options ride the entry into the train"

## 2. Import (target: the bridge queue empty after one import)

- [ ] 2.1 Write first `packages/gatehouse_openspec/test/gatehouse/open_spec/land_bridge_import_test.exs` for `coding-loop/FR-963/S1` and `S2` with a fixture bridge directory; red on the base. Then add `import --bridge DIR` and the `status` count (design D3). Verify the test passes. {after: 1.1} {tokens: 30000} {tier: standard}
  Fault-injection plan: packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex -- import without the `imported_from` mark
  Caught-by plan: packages/gatehouse_openspec/test/gatehouse/open_spec/land_bridge_import_test.exs -- "a bridge queue is imported in order, once"
  Fault-injection plan: packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex -- stop at the first unreadable entry
  Caught-by plan: packages/gatehouse_openspec/test/gatehouse/open_spec/land_bridge_import_test.exs -- "an unreadable entry is named, the rest import"

- [ ] 2.2 Name `mix gatehouse.land enqueue BRANCH --approve ...` in the orchestrator skill's train section and the lane brief template in place of the bridge's `add` line. Verify `mix openspec.check` passes. {after: 2.1} {no-behavior: text only} {tokens: 6000} {tier: standard}

## 3. Gates and measurement

- [ ] 3.1 Run the lane gate on the check host, `mix openspec.check`, `mix gatehouse.openspec.ids` and `openspec validate carry-the-train-bridges-verbs-into-the-land-queue --strict`. Verify each exits 0. {after: 2.2} {no-behavior: gate runs; no logic} {tokens: 8000} {tier: standard}
- [ ] 3.2 {needs: host dev1} One week after `keep-one-train-in-flight` task 4.2, record `bridge_lines`, the hand copies of the bridge and the lane briefs that still queue through it, in design.md `## Evidence` as MEASURED against 1187 and 10. {after: 3.1} {no-behavior: a measurement} {tokens: 4000} {tier: standard}
