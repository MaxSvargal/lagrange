## 1. Unread settings refuse the converge (target: 0 converges that exit 0 with an unread `lagrange_` variable)

- [ ] 1.1 Write `deployment/FR-555/S1` to `S3` first in `packages/lagrange_host/test/lagrange_host/read_vars_test.exs`, with a scratch host repository whose host vars set `lagrange_loop_lane_gate_budget`, a scratch roles tree with the lane gate defaults, and a runner stub that records whether `ansible-playbook` ran. S1 is red on the base, which runs Ansible. Then add `LagrangeHost.ReadVars` and its step in the converge's `with` chain (design D1). Verify S1 to S3. Oracle: a check that reads only `defaults/` fails S2's template case. {tokens: 60000} {tier: standard}

## 2. Pending settings (target: every planned name tied to an open change)

- [ ] 2.1 Write `deployment/FR-556/S1` and `S2` first in `packages/lagrange_host/test/lagrange_host/read_vars_test.exs`, with a scratch `openspec/changes/` that holds the named change, then only its archive. Both are red on the base. Then read `pending_settings:` in `LagrangeHost.load/1` and add the warning and the archived refusal (design D2). Verify S1 and S2. Oracle: a check that treats `archive/` as open passes S2. Document `pending_settings:` in `packages/lagrange_host/usage-rules/hosts.md`. {tokens: 30000} {tier: standard}

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate refuse-a-host-setting-no-role-reads --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
