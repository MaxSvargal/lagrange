## 1. The pass

- [ ] 1.1 Write `coding-loop/FR-2131/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/gap_drafts_test.exs` with a fake gap source, a fake draft writer and a fake clock; S1 is red on the base. Then add the behaviour in `packages/lagrange_loop/lib/lagrange/loop/gap_source.ex`, Lagrange's source over `ops/baselines/unlinked_scenarios.baseline`, the `gap_sources:` setting, the pass in `packages/lagrange_loop/lib/lagrange/loop/watch.ex` and its item in `packages/lagrange_loop/lib/lagrange/loop/inbox.ex`. Fault-injection plan: keep a draft that fails readiness (caught by S2); run a pass per tick (caught by S3). {tokens: 70000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/gap_drafts_test.exs` green.

## 2. Figures and gates

- [ ] 2.1 {no-behavior: a measurement} Before 1.1 lands, record the hours each seat ran under target with cause `no_work` over the 7 days before, from `mix lagrange.loop metrics`, as `MEASURED <date>` in `docs/agents/measurements.md`. Verify: the figures and the command are written there. {tokens: 10000} {tier: standard}
- [ ] 2.2 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate draft-from-gaps-when-approved-work-runs-low --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
