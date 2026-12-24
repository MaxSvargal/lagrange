## 1. The plan landing pushes

- [ ] 1.1 Write `coding-loop/FR-933/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/plan_push_test.exs`; both red while `plan_landed` records no `pushed`. Then pass `push: green?` to `Land.land` in `PlanRun.land/8` by design D1 and record `pushed`. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/plan_push_test.exs test/lagrange/loop/plan_test.exs test/lagrange/loop/plan_approval_test.exs`. {tier: standard}
  Fault-injection plan: pass `push: false` always; S1 fails on the mirror's `main`.
  Oracle: the mirror's `main` equals the `merge` of `plan_landed` under `push: true` and is unchanged without it.

## 2. Gates

- [ ] 2.1 Run `mix openspec.check`. Verify it is green. {no-behavior: gate run} {tier: standard}
