# Tasks

Orchestrator order of 2026-12-19 (lane lgmigchain-1219); see proposal.md for the evidence.

## 1. Landing and build roots

- [x] 1.1 `mix lagrange.ship` builds the migration chain a branch changes before the push (`coding-loop/FR-10242`). Verify: `MIX_ENV=test mix test test/land_test.exs` in ops green. {tier: deep}
  Fault-injection: ops/lib/ship.ex -- `chain(ctx, main)` dropped from `build/2`; the branch with the broken chain landed
  Caught-by: ops/test/land_test.exs -- ship: a branch whose migrations do not build on a scratch database stays
- [x] 1.2 The SessionStart hook repoints a build root's dangling links (`testing/FR-9333`). Verify: `mix test test/claude_plugin_session_start_test.exs` in packages/gatehouse_openspec green. {tier: standard}
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh -- the build root case pattern made `_build/never`; the copied `priv` link stayed dangling
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs -- testing/FR-9333/S1 a build root copied from _build/test gets its priv links back
