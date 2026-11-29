## 1. The heavy gate's env

- [ ] 1.1 Write `coding-loop/FR-419/S3` first in `packages/lagrange_loop/test/lagrange/loop/heavy_gate_schedulers_test.exs` through a stand-in gate script; red on the base, where a `prepush` under `GATEHOUSE_HOST_HEAVY_RUNS=1` gets `GATEHOUSE_SEATS=12` and `+S 2:2`. Then give `Lagrange.Loop.VmSchedulers.env/1` a `:heavy` option that, under a host bound, puts the bound in `GATEHOUSE_SEATS` and leaves `+S` out, and have `Lagrange.Loop.Gate.check/4` pass it for `prepush`. Verify S3 and the existing `coding-loop/FR-419/S1` and `S2`. Oracle: a `+S` left in for the heavy gate, or the turns' seats kept, fails S3; marking every gate heavy fails its `precommit` half. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/heavy_gate_schedulers_test.exs test/lagrange/loop/vm_schedulers_test.exs` - 6 passed; S3's first test red on the base (`ERL_AFLAGS` `+S 2:2 ...` and `GATEHOUSE_SEATS=12` for the prepush).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- `check/4` passed `heavy: false` for every gate
  Caught-by: packages/lagrange_loop/test/lagrange/loop/heavy_gate_schedulers_test.exs:48 -- "a heavy gate under a host bound takes the bound's seats and no +S"

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate start-a-heavy-gate-on-the-hosts-cores --strict`. Verify that each exits 0. {no-behavior: gate runs} {tokens: 20000}
  Verify: `mix precommit` green on tree be288eb3af2a (base main fd0b0ded3), `mix gatehouse.openspec.ids` 0 collisions, `mix gatehouse.openspec.check` clean, `openspec validate start-a-heavy-gate-on-the-hosts-cores --strict` valid; each exit 0.
