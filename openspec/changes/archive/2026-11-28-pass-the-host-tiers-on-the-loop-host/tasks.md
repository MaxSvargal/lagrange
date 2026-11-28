## 1. The scenarios on the loop host (`deployment/FR-1525`)

- [x] 1.1 Make the `loop_host` molecule scenario converge on 217: find which step expects `/home/dev1/.ssh/authorized_keys` and have the scenario's prepare create it (or the role create it), then tag the test with `deployment/FR-1525/S1`. {tokens: 60000}
  Verify: `mix test test/host_loop_molecule_test.exs test/host_loop_topology_test.exs --include docker` passes on the loop host.
- [x] 1.2 Make the pg-upgrade scenario's container hold python3-apt, the apt keys and the passwd facts its check mode reads, then tag the test with `deployment/FR-1525/S2`. {tokens: 60000}
  Verify: `mix test test/pg_upgrade_scenario_test.exs --include docker` passes on the loop host.

## 2. Gates

- [x] 2.1 `mix precommit`; the loop checkout's next prepush on 217 is green on these tiers. {tokens: 10000}
