## 1. Ignore unknown profile keys (`coding-loop/FR-2038`)

- [x] 1.1 Write `coding-loop/FR-2038/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/host_profile_test.exs` with a temporary profile file named by `LAGRANGE_LOOP_HOST`; S1 is red on the base, which refuses `future_knob`. Then change `closed/2` in `packages/lagrange_loop/lib/lagrange/loop/host_profile.ex` to refuse only keys of the `loop:` settings, carry the other unknown keys as `ignored` on the profile, log the warning once at watch start and print them in the profile block of `status`. Oracle: the `status --json` profile block, the captured log and the refusal text. Fault-injection plan: ignore every unknown key including `loop:` settings (caught by S2); ignore a known key whose value fails validation (caught by S3); drop the warning (caught by S1). {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/host_profile_test.exs` green; S1 to S3 pass.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:551 -- `closed/2` refuses no `loop:` setting key
  Caught-by: packages/lagrange_loop/test/lagrange/loop/host_profile_test.exs:155 -- "a key of the loop: settings still refuses the profile"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:501 -- the load logs no warning for an ignored key
  Caught-by: packages/lagrange_loop/test/lagrange/loop/host_profile_test.exs:130 -- "a key this loop does not know is ignored with one warning"

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate let-an-older-loop-read-a-newer-host-profile --strict` and the precommit gate. Verify each exits 0. {tokens: 10000}
