## 1. The owner and the age (`deployment/FR-1584`)

- [ ] 1.1 Write `deployment/FR-1584/S1` to `S4` first in `packages/lagrange_host/test/mirror_green_owner_test.exs` over a bare fixture mirror and a fake unit list; S1 and S2 are red on the base (the estate check reads neither). Then add the declared proving check host to the estate row, the unit read, the age read and the check's two lines. Fault-injection plan: skip the unit read (caught by S1); name an age when green equals main (caught by S3); read the author time instead of the committer time (caught by S2). {tokens: 45000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/mirror_green_owner_test.exs` green (run on the check host).

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate name-a-mirror-green-with-no-owner-or-older-than-its-bound --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
