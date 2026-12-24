## 1. Publish (target: every gate host row on the mirror)

- [ ] 1.1 Write first `packages/gatehouse/test/gatehouse/verdict_publish_test.exs` for `gates/FR-092/S1` and `S2` with two fixture checkouts and a bare mirror; red on the base, which has no task. Then add `Gatehouse.VerdictPublish` and `mix gatehouse.verdicts.publish` (design D1, D2). Verify `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/verdict_publish_test.exs` passes. {tokens: 35000} {tier: standard}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/verdict_publish.ex -- push without the lease, so the second writer overwrites the first
  Caught-by plan: packages/gatehouse/test/gatehouse/verdict_publish_test.exs -- "two writers both land"
  Fault-injection plan: packages/gatehouse/lib/gatehouse/verdict_publish.ex -- note the commit object instead of its tree
  Caught-by plan: packages/gatehouse/test/gatehouse/verdict_publish_test.exs -- "a gate host's row reaches the mirror"

- [ ] 1.2 Write first `packages/lagrange_host/test/loop_host_verdict_ref_writer_test.exs` for `gates/FR-092/S3`, rendering the mirror `pre-receive` with a writer list; red on the base. Then add the writer check to the `loop_host` role's mirror `templates/pre-receive.j2` (new here, or the hook `coding-loop/FR-781` adds when that lands first) and make `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` run `mix gatehouse.verdicts.publish` after each recorded run (design D3). Verify the test passes and `shellcheck` is green. {after: 1.1} {tokens: 25000} {tier: standard}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/templates/pre-receive.j2 -- the writer check matches any account
  Caught-by plan: packages/lagrange_host/test/loop_host_verdict_ref_writer_test.exs -- "a non-gate account cannot write verdicts"

## 2. Read (target: lane_push_refused_green 0)

- [ ] 2.1 Write first `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_push_published_test.exs` for `gates/FR-093/S1` and `S3`, and add `gates/FR-093/S2` to `verdict_publish_test.exs`; red on the base, whose reader is local only. Then extend `Gatehouse.Verdicts.fetch/3` (design D4) and make `Gatehouse.OpenSpec.LanePush` and `mix gatehouse.passed` read through it. Verify both test files pass. {after: 1.1} {tokens: 35000} {tier: standard}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/verdicts.ex -- accept a published row under any fingerprint
  Caught-by plan: packages/gatehouse/test/gatehouse/verdict_publish_test.exs -- "a row under another fingerprint is not trusted"
  Fault-injection plan: packages/gatehouse/lib/gatehouse/verdicts.ex -- a failed fetch raises instead of falling back
  Caught-by plan: packages/gatehouse_openspec/test/gatehouse/open_spec/lane_push_published_test.exs -- "an unreachable mirror falls back and says so"

- [ ] 2.2 Replace the import and sync lines of the lane protocol skill's hand-back (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/`) and `packages/gatehouse/usage-rules.md` with the published read. Verify `mix openspec.check` passes. {after: 2.1} {no-behavior: text only} {tokens: 6000} {tier: standard}

## 3. Gates and measurement

- [ ] 3.1 Run the lane gate on the check host, `mix openspec.check`, `mix gatehouse.openspec.ids` and `openspec validate publish-gate-verdicts-on-the-mirror --strict`. Verify each exits 0. {after: 2.2} {no-behavior: gate runs; no logic} {tokens: 8000} {tier: standard}
- [ ] 3.2 One week after the check host publishes, count `hand_verdict_imports` and `lane_push_refused_green` in the lane reports and record them in design.md `## Evidence` as MEASURED against 1 and 2. {after: 3.1} {no-behavior: a measurement} {tokens: 4000} {tier: standard}
