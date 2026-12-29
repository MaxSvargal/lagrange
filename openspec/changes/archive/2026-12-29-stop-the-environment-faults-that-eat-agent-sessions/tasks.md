## 1. Environment faults that eat agent sessions

- [x] 1.1 A turn as a pool account owns Phoenix's template target (`coding-loop/FR-10457`). Verify: `mix test test/lagrange/loop/build_per_account_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex -- the `core_components.ex.eex` replacement removed; the inode stayed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/build_per_account_test.exs -- a turn makes Phoenix's template target its own, contents kept
- [x] 1.2 `mix lagrange.focus` with no docker runs `lagrange-lane-run files:` and says so (`coding-loop/FR-10458`). Verify: `mix test test/lagrange/loop/focused_tests_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/focused_tests.ex -- `local_or_seat/3` always running `local/2`; mix test ran here
  Caught-by: packages/lagrange_loop/test/lagrange/loop/focused_tests_test.exs -- with no docker here the local run goes to lagrange-lane-run and says so
- [x] 1.3 The Ecto store's migration is guarded on its runner (`accounts/FR-103`). Verify: `mix test test/visitor_sign_in/store_ecto_guard_test.exs` in packages/visitor_sign_in green. {tier: deep}
  Fault-injection: packages/visitor_sign_in/lib/visitor_sign_in/store/ecto.ex -- the guard back on `Ecto.Migration`; the warning printed
  Caught-by: packages/visitor_sign_in/test/visitor_sign_in/store_ecto_guard_test.exs -- with Ecto.Migration loaded and no runner the migration module is left out, unwarned
- [x] 1.4 `mix gatehouse.openspec.task` compiles nothing on a built checkout (`testing/FR-12193`). Verify: `GATEHOUSE_SCRATCH_PROJECT=1 mix test test/gatehouse/openspec_task_alias_build_test.exs` in packages/gatehouse green. {tier: deep}
  Fault-injection: packages/gatehouse/priv/mix/step_alias.exs -- the `gatehouse.openspec.task` row removed; the dependency compile ran
  Caught-by: packages/gatehouse/test/gatehouse/openspec_task_alias_build_test.exs -- a task check on a built checkout compiles nothing
- [x] 1.5 A switched slot invokes the platform's skills by name (`coding-loop/FR-10459`). Verify: `mix test test/lagrange/loop/slot_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/slot.ex -- `link_skills/1` not called; `Skills.find/2` returned `:error`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/slot_test.exs -- a switched slot invokes the platform's skills by name and stays clean
- [x] 1.6 Package test configs reach a socket `PGHOST` with the OS user, as the product's own config does (`packages/dated_records/config/test.exs` and `packages/_template` in RESHER). {tier: deep} {no-behavior: moved to adopt-finished-platform-changes-in-the-products}
- [x] 1.7 `mix lagrange.focus` loads the build in place and compiles nothing on a built checkout (`coding-loop/FR-10458/S2`). Verify: `mix test test/lagrange/loop/mix_alias_test.exs` in packages/lagrange_loop green.
  Fault-injection: packages/lagrange_loop/priv/mix/loop_alias.exs -- the `lagrange.focus` row removed; Mix recompiled the stale dependency first
  Caught-by: packages/lagrange_loop/test/lagrange/loop/mix_alias_test.exs -- a focused run on a built checkout compiles nothing

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate stop-the-environment-faults-that-eat-agent-sessions --strict`. Verify each exits 0. {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
