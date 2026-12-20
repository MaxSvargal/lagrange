## 1. The roadmap and a scope deferral (`verification/FR-10634`)

- [x] 1.1 `Gatehouse.OpenSpec.Roadmap.graph/3` reads a person's scope hold (`hold_kind: scope` or the deferral words), leaves its unmet edges out of `unmet` and gives them as `starts_without`; a row gives `starts_without` and holds the open tasks naming the deferred change; `Gatehouse.OpenSpec.Status` knows `hold_kind`, in `packages/gatehouse_openspec/lib/gatehouse/open_spec/roadmap.ex` and `packages/gatehouse_openspec/lib/gatehouse/open_spec/status.ex`; scenarios `verification/FR-10634/S1` and `verification/FR-10634/S2` in `packages/gatehouse_openspec/test/gatehouse/open_spec/owner_deferral_test.exs`. {tokens: 20000} {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/roadmap.ex:215 -- `owner_deferral/1` returns nil for every hold.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/owner_deferral_test.exs:32 -- both `verification/FR-10634/S1` tests (reports waits on goldens).
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/owner_deferral_test.exs` green.

## 2. The watch's record (`coding-loop/FR-10464`)

- [x] 2.1 `Lagrange.Loop.Inbox.starts_without/2` keeps one item per dependent through `sync/3`; `Lagrange.Loop.Watch` reads `starts_without` into its rows and calls it each tick; `Lagrange.Loop.FileHold.unhold/3` and `Lagrange.Loop.Followup` drop `hold_kind:` with `hold:`, in `packages/lagrange_loop/lib/lagrange/loop/inbox.ex`, `packages/lagrange_loop/lib/lagrange/loop/watch.ex`, `packages/lagrange_loop/lib/lagrange/loop/file_hold.ex` and `packages/lagrange_loop/lib/lagrange/loop/followup.ex`; scenario `coding-loop/FR-10464/S1` in `packages/lagrange_loop/test/lagrange/loop/starts_without_test.exs`; `docs/agents/conventions.md` documents `hold_kind:`. {tokens: 15000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex:440 -- the `deps != %{}` filter dropped, so a dependent with nothing deferred gets an item
  Caught-by: packages/lagrange_loop/test/lagrange/loop/starts_without_test.exs:23 -- `coding-loop/FR-10464/S1` (an item with no reason for `ledger`)
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/starts_without_test.exs` green.
