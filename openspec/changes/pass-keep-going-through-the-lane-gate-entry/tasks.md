## 1. The option (`gates/FR-1579`)

- [ ] 1.1 Write `gates/FR-1579/S1` to `S3` first in `packages/lagrange_host/test/lane_gate_keep_going_test.exs` over the entry script with a fake gate; S1 is red on the base, which refuses the flag. Then add the flag to the entry and the header line. Fault-injection plan: set the setting for the host (caught by S3); accept the flag and ignore it (caught by S1); drop the list of later steps from the verdict (caught by S1). {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/lane_gate_keep_going_test.exs` green (run on the check host).

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate pass-keep-going-through-the-lane-gate-entry --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
