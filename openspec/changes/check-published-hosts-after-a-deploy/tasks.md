## 1. Alerts

- [x] 1.1 Write `observability/FR-013/S1` in `packages/lagrange_observability/test/lagrange/observability/alert_resolution_test.exs`; it is red on `main` with `argument prefix is required`. Allow the empty prefix on the `:firing` read. Verify with `cd packages/lagrange_observability && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/observability/alert_resolution_test.exs`.
  Fault-injection: dropped the `allow_empty?` constraint
  Caught-by: observability/FR-013/S1

## 2. Published hosts

- [x] 2.1 Write `deployment/FR-311/S1` in `packages/lagrange_hosting/test/lagrange/hosting/published_hosts_test.exs`, then add `Lagrange.Hosting.PublishedHosts.hostnames/0` and its line in `host-health.sh`.
- [x] 2.2 Write `deployment/FR-311/S2`-`S4` and `FR-312/S1`-`S2` in `packages/lagrange_host/test/host_published_test.exs`, then add `LagrangeHost.Published`, `published_sample`, the probe and the merge check in `mix host.deploy`. Verify with `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/host_published_test.exs test/host_deploy_health_test.exs test/host_health_script_test.exs`.

## 3. Host tasks

- [x] 3.1 Write `deployment/FR-313/S1`-`S2` and `FR-314/S1`-`S2`, then split `host-eval.sh` out of `host-health.sh` and add `mix host.eval` and `mix host.sites`.

## 4. Gates

- [x] 4.1 Run `mix precommit` and `mix openspec.check`. Verify that each exits 0. {no-behavior: gate runs; no logic}
