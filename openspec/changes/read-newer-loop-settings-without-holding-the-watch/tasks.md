## 1. The lenient read (`coding-loop/FR-1990`)

- [ ] 1.1 Write `coding-loop/FR-1990/S4` first in `packages/gatehouse/test/gatehouse/config_test.exs`; it is green on the base and guards the strict read. Then add to `Gatehouse.Config` a read that returns the config without the unknown top-level keys and the list of those keys, leaving `load/1` and `validate/1` strict. {tier: standard}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/config.ex -- make `validate/1` drop unknown keys too; S4 sees no error and fails.
  Verify: `cd packages/gatehouse && mix test test/gatehouse/config_test.exs` green on the 178 lane gate. {tokens: 15000}
- [ ] 1.2 After 1.1, write `coding-loop/FR-1990/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/watch_pin_test.exs` over a fixture base; S1 is red on the base, where `Pin.settings/3` (`packages/lagrange_loop/lib/lagrange/loop/pin.ex:159`) holds the watch. Then read the settings with the lenient read at `packages/lagrange_loop/lib/lagrange/loop/watch.ex:94`, write the item naming the left-out keys, and close it on a clean read. {tier: standard}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/pin.ex -- rescue every `ArgumentError` as unknown keys; S2 starts a loop and fails.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- never close the item; S3 finds it open and fails.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_pin_test.exs` green on the 178 lane gate. {tokens: 30000}

## 2. Gates and the probe

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate read-newer-loop-settings-without-holding-the-watch --strict` and the 178 lane gate's precommit and `affected`. Verify each exits 0. {after: 1.2} {tokens: 8000} {tier: standard}
- [ ] 2.2 {probe} {no-behavior: a measurement} After landing, run the probe of the proposal's `## Metric` on the loops host and write the `Probe-result:` note here beside the 2026-12-01 figures. Verify: dated after the newest commit of this change, `exit 0`. {after: 2.1} {tokens: 3000} {tier: standard}
