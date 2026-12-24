## 1. Name the machine cause

- [ ] 1.1 Write `coding-loop/FR-2061/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/machine_check_test.exs` with a temporary slot, red on the base, which addresses every case to the person. Then add `Lagrange.Loop.MachineCheck` (design D1) and its call before a person park in `Lagrange.Loop.Runner` (design D2). Fault-injection plan: run the checks after the ask is built; S1 keeps the person addressee. Second: let a raising check fail the park; S3's raising variant hides the ask. Oracle: a check of `deps` alone fails S2. {tokens: 35000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/machine_check_test.exs` green.

## 2. Retry when green

- [ ] 2.1 Write `coding-loop/FR-2062/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/steward_machine_retry_test.exs` with `Lagrange.Loop.Test.StewardCase`, red on the base, which has no such kinds. Then add the check of design D3 to the steward's `retry` and the slot rebuild before the task. Fault-injection plan: check the park's host instead of the loop's current host; S2 waits. Oracle: counting a `waiting` pass as a retry fails S1 on the retry count. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/steward_machine_retry_test.exs` green.

## 3. Gates

- [ ] 3.1 Run `mix openspec.check` and `openspec validate address-machine-causes-to-the-steward --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 6000} {tier: standard}
