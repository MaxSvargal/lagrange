## 1. The shim and the seat

- [ ] 1.1 Write `coding-loop/FR-1919/S1` and `deployment/FR-1676/S1` to `S5` and `deployment/FR-1677/S1` first in `packages/lagrange_host/test/loop_host_mix_test.exs`; they are red on the base, which has no `lagrange-mix`. Then write `files/lagrange-mix`, `files/lagrange-mix-seat`, the `mix:SPEC` gate of `files/lagrange-lane-gate`, `tasks/nobuild.yml` and `templates/lagrange-mix.env.j2`. Fault-injection plan: leave `_build` in the sent tree (caught by S1, "seat has the sender's _build"); apply the whole work-tree commit back instead of its diff (caught by S1, the index and untracked file); treat exit 75 as a failure (caught by FR-1676/S2); fall back on any non-zero exit (caught by FR-1676/S2 and S3). {tokens: 80000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_mix_test.exs` green on 178.
- [ ] 1.2 Write `deployment/FR-1676/S7` first in `packages/lagrange_host/test/loop_host_mix_test.exs` with a stub ssh that records each call and an older cached build; red on the base, where only `lagrange.loop` runs here (`files/lagrange-mix`, `vm=1`). Then run the two hook tasks here on the tree's cached build, else the newest cached build of the repository, else the toolchain's mix at nice 19, in `files/lagrange-mix`. Fault-injection plan: keep the hook tasks on the seat path (caught by S7, the stub ssh records a call); take only the tree's own cached build (caught by S7, the bundle is sent). {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_mix_test.exs` green on 178.

## 2. The health alerts

- [ ] 2.1 Write `coding-loop/FR-1920/S1` first in `packages/lagrange_host/test/loop_host_health_test.exs` and `S2` in `packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs`; red on the base. Then the collector's builds and fallbacks in `files/lagrange-health-units` and the findings in `Lagrange.Loop.HealthPass.Units`. Fault-injection plan: skip beams with any marker (caught by S1, pid 101); drop the age bound (caught by S1, pid 104); raise nothing for a fallback row (caught by S2). {tokens: 30000} {tier: standard}
  Verify: both test files green on 178.

## 3. Slots hold sources only

- [ ] 3.1 Once the loop host runs `lagrange-mix`, remove the warm seed (`Lagrange.Loop.Warm` fill, seed, refresh) and the slot's `deps.get` and `compile` in `Lagrange.Loop.Worktree.warm/3`, with their tests, superseding `coding-loop/FR-1902` and `coding-loop/FR-1903`. Fault-injection plan: keep `Warm.refresh/4` in the watch tick (caught by a watch test that asserts no seed build). {tokens: 60000}
  Verify: `packages/lagrange_loop` slot and warm tests green on 178, and no `_build` under `/home/dev1/loops/_loop/slots`.

## 4. Gates

- [ ] 4.1 Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate build-and-test-only-on-the-check-host --strict` and the 178 `step:affected` gate. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
