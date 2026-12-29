## 1. The plan landing pushes

- [x] 1.1 Write `coding-loop/FR-933/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/plan_push_test.exs`; both red while `plan_landed` records no `pushed`. Then pass `push: green?` to `Land.land` in `PlanRun.land/8` by design D1 and record `pushed`. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/plan_push_test.exs test/lagrange/loop/plan_test.exs test/lagrange/loop/plan_approval_test.exs`. {tier: standard}
  Fault-injection plan: pass `push: false` always; S1 fails on the mirror's `main`.
  Oracle: the mirror's `main` equals the `merge` of `plan_landed` under `push: true` and is unchanged without it.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/plan_run.ex -- the plan landing passes push: false to Land.land
  Caught-by: packages/lagrange_loop/test/lagrange/loop/plan_push_test.exs -- "under push: true the plan landing is pushed to the mirror's main"

## 2. Gates

- [x] 2.1 Run `mix openspec.check`. Verify it is green. {no-behavior: gate run} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
