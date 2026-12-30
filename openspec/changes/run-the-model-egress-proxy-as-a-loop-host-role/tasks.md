## 1. The proxy (`deployment/FR-2208`)

- [ ] 1.1 Write `deployment/FR-2208/S1` to `S4` in `packages/lagrange_host/test/egress_proxy_role_test.exs` and the adoption script's plain test in `packages/lagrange_host/test/egress_proxy_adopt_test.exs`, then the role `packages/lagrange_host/priv/ansible/roles/egress_proxy` (defaults, `tasks/main.yml`, `tasks/proxy.yml`, `tasks/start.yml`, `files/lagrange-egress-adopt`, the config and unit templates) and its entry in `roles.exs` with `python3-yaml` in the loop packages (design D1, D2, D8). Fault-injection plan: the adoption script writing mode 0644 fails the adoption test; templating `secret:` into the config fails S2. {tokens: 80000}
  Verify: `mix test test/egress_proxy_adopt_test.exs` green; `mix test test/egress_proxy_role_test.exs --only local_play` where `mix test.tiers` runs local plays.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/egress_proxy/files/lagrange-egress-adopt -- the adopted file is written with mode 0644
  Caught-by: packages/lagrange_host/test/egress_proxy_adopt_test.exs -- "two proxies move, printed as a count only, and a second run keeps the file"
  Open: `secret:` in the config against S2 needs a host that runs local plays.

## 2. The second path (`deployment/FR-2209`)

- [ ] 2.1 Write `deployment/FR-2209/S1` to `S3` in `packages/lagrange_host/test/egress_proxy_role_test.exs`, then `templates/exit.yaml.j2`, `tasks/tunnel.yml`, `tasks/exit.yml`, the tunnel unit and the exit account in the access role's `AllowUsers` (design D3, D5). Fault-injection plan: `use: [exit, upstream]` fails S1; dropping `from=` fails S3. {tokens: 50000} {tier: standard}
  Verify: the role test where local plays run.
  Open: both planned faults need a host that runs local plays.

## 3. The probe and its alert (`deployment/FR-2210`)

- [ ] 3.1 Write `deployment/FR-2210/S1` to `S3` in `packages/lagrange_host/test/egress_proxy_probe_test.exs` with a stub curl, and S4 in the role test, then `files/lagrange-egress-probe`, its service and timer, and the probe's pair in `LAGRANGE_UNIT_LOGS` of `roles/loop_host/templates/lagrange-health.service.j2` (design D4, D6). Fault-injection plan: counting 403 as alive fails S3. {tokens: 40000} {tier: standard}
  Verify: `mix test test/egress_proxy_probe_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/egress_proxy/files/lagrange-egress-probe -- a 403 counts as alive
  Caught-by: packages/lagrange_host/test/egress_proxy_probe_test.exs -- "a region block through the port is down"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/egress_proxy/files/lagrange-egress-probe -- the probe exits 0 when the exit is down
  Caught-by: packages/lagrange_host/test/egress_proxy_probe_test.exs -- "the exit down while the proxy answers is degraded"
  Open: S4 in the role test needs a host that runs local plays.

- [ ] 3.2 Write `deployment/FR-2210/S5` in `packages/lagrange_loop/test/lagrange/loop/dead_tunnel_alert_test.exs` over the real probe and collector, and give `ExecStopPost` its own line in `roles/loop_host/templates/lagrange-health.service.j2`: the block tag that ended `ExecStart` took the newline, so the pass refused `--sloExecStopPost` and no finding reached the inbox (`packages/lagrange_host/test/template_line_ends_test.exs`). {tokens: 20000} {tier: standard}
  Verify: both tests are green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-health.service.j2 -- the empty line after `ExecStart` is gone
  Caught-by: packages/lagrange_host/test/template_line_ends_test.exs -- "a text line that ends in a block tag is followed by an empty line"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml -- the health pass runs every ten minutes
  Caught-by: packages/lagrange_loop/test/lagrange/loop/dead_tunnel_alert_test.exs -- "the timers bring it there within ten minutes"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/egress_proxy/files/lagrange-egress-probe -- the probe exits 0 when the exit is down
  Caught-by: packages/lagrange_loop/test/lagrange/loop/dead_tunnel_alert_test.exs -- "a dead tunnel is one alert naming it, and a tunnel that is back closes it"

## 4. The launchers (`deployment/FR-2211`)

- [ ] 4.1 Write `deployment/FR-2211/S1` in the role test and S2 in `packages/lagrange_host/test/lagrange_as_test.exs`, then the env file, the profile script, the steward drop-in and the env lines of `roles/toolchain/templates/lagrange-as.j2` (design D7). Fault-injection plan: passing every line of the env file lets `LD_PRELOAD` through and fails S2. {tokens: 30000} {tier: standard}
  Verify: `mix test test/lagrange_as_test.exs --include local_play` green.
  Open: S1 and S2 need a host that runs local plays.

## 5. Gates and the converge

- [ ] 5.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate run-the-model-egress-proxy-as-a-loop-host-role --strict` and the precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
- [ ] 5.2 {no-behavior: a converge and a measurement} After landing, converge 178, add the printed key to 130's `lagrange_egress_exit_clients`, converge 130, and read `/run/lagrange-egress-probe/status` on 178 for a week against the proposal's Metric, recorded with `MEASURED <date>`. {tokens: 10000} {tier: standard}
