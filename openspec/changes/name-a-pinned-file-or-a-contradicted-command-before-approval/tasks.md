## 1. Pinned files (target: no pinned file met after approval)

- [ ] 1.1 Write first `packages/gatehouse_openspec/test/gatehouse/open_spec/graph_check_pinned_test.exs` for `verification/FR-9122/S1` to `S3` over a fixture OpenSpec tree in a temporary git repository; S1 is red on the base, which has no `pinned` kind. Then add `Gatehouse.OpenSpec.GraphCheck.Pinned` and its kind in `Gatehouse.OpenSpec.GraphCheck` (design D1). Verify `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/graph_check_pinned_test.exs test/gatehouse/open_spec/graph_check_test.exs` passes. {tokens: 35000} {tier: standard}
  Fault-injection plan: packages/gatehouse_openspec/lib/gatehouse/open_spec/graph_check/pinned.ex -- read only approved changes and skip the archive
  Caught-by plan: packages/gatehouse_openspec/test/gatehouse/open_spec/graph_check_pinned_test.exs -- "a draft task on a pinned script blocks"
  Fault-injection plan: packages/gatehouse_openspec/lib/gatehouse/open_spec/graph_check/pinned.ex -- count every literal as a path
  Caught-by plan: packages/gatehouse_openspec/test/gatehouse/open_spec/graph_check_pinned_test.exs -- "a literal that is no tracked path pins nothing"

## 2. Flags and settings (target: no contradicts_flag met after approval)

- [ ] 2.1 Write first `packages/gatehouse_openspec/test/gatehouse/open_spec/graph_check_flags_test.exs` for `verification/FR-1430/S1` to `S3`; S1 and S3 are red on the base. Then add `Gatehouse.OpenSpec.GraphCheck.Flags` and its two kinds (design D2). Verify the new file and `graph_check_test.exs` pass. {after: 1.1} {tokens: 35000} {tier: standard}
  Fault-injection plan: packages/gatehouse_openspec/lib/gatehouse/open_spec/graph_check/flags.ex -- compare flag values instead of flag names
  Caught-by plan: packages/gatehouse_openspec/test/gatehouse/open_spec/graph_check_flags_test.exs -- "an unconditioned pause against a refusal blocks"
  Fault-injection plan: packages/gatehouse_openspec/lib/gatehouse/open_spec/graph_check/flags.ex -- compare the task name alone, without the flag set
  Caught-by plan: packages/gatehouse_openspec/test/gatehouse/open_spec/graph_check_flags_test.exs -- "a different flag set is no contradiction"

## 3. Gates and measurement

- [ ] 3.1 Run the lane gate on the check host, `mix openspec.check`, `mix gatehouse.openspec.ids` and `openspec validate name-a-pinned-file-or-a-contradicted-command-before-approval --strict`. Verify each exits 0. {after: 2.1} {no-behavior: gate runs; no logic} {tokens: 8000} {tier: standard}
- [ ] 3.2 Run the graph check over every open draft once after 2.1 lands and two weeks later count `post_approval_contradictions` in the merge wave and train reports; record both in design.md `## Evidence` as MEASURED against 5. {after: 3.1} {no-behavior: a measurement} {tokens: 5000} {tier: standard}
