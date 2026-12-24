## 1. The fleet brings the steward

- [ ] 1.1 Write `deployment/FR-2202/S1` first in `packages/lagrange_host/test/fleet_steward_test.exs`, red on the base, which derives no steward value. Then add the `steward:` key and the derived `steward` and `steward_policy` values of design D1 to `LagrangeHost.Fleet.derive/2`. Fault-injection plan: derive the steward for a `:check` row too; S1 fails on `b`. Oracle: a derive that copies the policy only when the row names it fails S1 on `a`. {tokens: 20000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/fleet_steward_test.exs test/fleet_test.exs` green.
- [ ] 1.2 Write `deployment/FR-2202/S2` and `S3` in the same file against the rendered role (the playbook render the host tests use). Then replace `lagrange_steward_enabled` and `lagrange_steward_policy` in the `loop_host` role by the fleet values, add the refusal and the unit removal of design D2. Fault-injection plan: keep `lagrange_steward_enabled` as a fallback; S3 does not fail. Oracle: removing units by name without the role header check fails S2 on a hand-written unit. {tokens: 35000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/fleet_steward_test.exs` green.

## 2. The no-loop alert

- [ ] 2.1 Write `coding-loop/FR-2060/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/steward_no_loop_test.exs` with `Lagrange.Loop.Test.StewardCase`, red on the base, which answers the ask. Then add the tick read of design D3 to `Lagrange.Loop.Steward` and the alert key to `Lagrange.Loop.HealthPass`. Fault-injection plan: read the tick of any repository instead of the pass's own; S1 answers. Oracle: an unreadable tick record that counts as fresh fails S1's fail-closed case. {tokens: 25000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/steward_no_loop_test.exs` green.

## 3. Gates

- [ ] 3.1 Run `mix openspec.check` and `openspec validate run-the-steward-wherever-the-fleet-runs-loops --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 6000} {tier: standard}
