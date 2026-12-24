## 1. The port and unowned lines (`verification/FR-1586`)

- [ ] 1.1 Write `verification/FR-1586/S1` to `S3` first in `packages/gatehouse/test/gatehouse/ceiling_ports_test.exs` (a VM started as a child with a small ceiling, as the existing ceiling test does); then add the two lines to `halt/2` in `packages/gatehouse/lib/gatehouse/ceiling.ex`. Fault-injection plan: rank by process memory only (caught by S1); raise on a closed port (caught by S3); print nothing without ports (caught by S2). {tokens: 35000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/ceiling_ports_test.exs` green (on the check host).

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate name-the-ports-and-unowned-binary-bytes-at-a-vm-ceiling-halt --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
