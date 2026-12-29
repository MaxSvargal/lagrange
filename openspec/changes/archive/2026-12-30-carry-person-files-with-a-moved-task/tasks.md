## 1. The move

- [x] 1.1 Write `verification/FR-10633/S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/later_test.exs`, red on the base, which leaves the marker on the source's name. Then copy the named person files in `Gatehouse.OpenSpec.Later`. Fault-injection plan: number the copies from 001; c40's own file is overwritten and S3 fails. Oracle: a copy `restore/1` leaves behind fails S3's last line. {tokens: 15000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/later_test.exs` green (`verification/FR-10633/S1`, `verification/FR-10633/S2`, `verification/FR-10633/S3`).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/later.ex -- numbered the copies from 001; did not hand the copies to `restore/1`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/later_test.exs:91 -- S3, red under each fault and on the base
