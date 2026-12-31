## 1. A seat run whose connection ended

- [x] 1.1 Write `deployment/FR-12312/S1` to `S5` first in `packages/lagrange_host/test/loop_host_mix_test.exs`, then keep the result of a mix run by its ticket and answer `--rejoin` in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`, and rejoin, start again once and end with 75 in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix`. {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_mix_test.exs` is green on a machine with `flock`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:880 -- a lost connection is not joined again
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs:363 -- a connection that ends ends no run

## 2. Two alarms that named no fault

- [x] 2.1 Write `deployment/FR-255/S5` first in `packages/lagrange_host/test/host_probe_loop_units_test.exs`, then accept the pinned platform's skill in `packages/lagrange_host/priv/bin/probe-loop.sh`. {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/host_probe_loop_units_test.exs` is green.
  Fault-injection: packages/lagrange_host/priv/bin/probe-loop.sh:143 -- the pinned platform is not looked at
  Caught-by: packages/lagrange_host/test/host_probe_loop_units_test.exs:159 -- FR-255/S5
- [x] 2.2 Write `verification/FR-1271/S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/metadata_keys_test.exs`, then read `owner` as `person` in `packages/gatehouse_openspec/lib/gatehouse/open_spec/metadata.ex`. {tokens: 8000} {tier: light}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/metadata_keys_test.exs` is green.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metadata.ex:17 -- owner is not read as person
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metadata_keys_test.exs:59 -- hold_by owner reads as person
