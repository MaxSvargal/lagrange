## 1. Admission awaits the probe (`sandbox/FR-1591`)

- [ ] 1.1 Write `sandbox/FR-1591/S1` to `S3` in `packages/lagrange_hosting/test/lagrange/hosting/beam/gateway_admission_test.exs` with stand-in conformance and probe modules; then let `Links.open/1` report the hello's probe verdict to an admitting caller, and `Admission.pass/1` await it before `mark_available`. {tokens: 30000}
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/beam/admission.ex -- mark the gateway available before awaiting the probe; return `{:ok, gateway}` on a timeout.
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/beam/gateway_admission_test.exs -- `sandbox/FR-1591/S1` (the row was available) and `sandbox/FR-1591/S3` (`{:ok, _}` returned).
  Verify: `cd packages/lagrange_hosting && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/hosting/beam/gateway_admission_test.exs` green.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate admit-a-gateway-on-its-workspace-probe --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 8000} {tier: gate}
