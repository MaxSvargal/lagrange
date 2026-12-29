## 1. Deaths in boot

- [x] 1.1 Keep one critical item for runs that die in `boot` on one cause and hold the starts to one probe per tick (`coding-loop/FR-12293`). Verify: `mix test test/lagrange/loop/boot_deaths_test.exs` in `packages/lagrange_loop`. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex:537 -- drop `BootDeaths.probe/2` from the decision; packages/lagrange_loop/lib/lagrange/loop/boot_deaths.ex:105 -- count a single death as repeated.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/boot_deaths_test.exs:57 -- "two deaths on one cause are one critical item and one probe a tick" (`coding-loop/FR-12293/S1`); line 77 -- "one death, or two on two causes, hold nothing" (`coding-loop/FR-12293/S2`).
