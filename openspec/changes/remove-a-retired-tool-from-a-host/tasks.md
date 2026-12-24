## 1. The role

- [ ] 1.1 Add `roles/retired_tools` with the guard (D2), default `lagrange_retired_tools: []` in `host_context`, and list the role last in `roles.exs` for the host, tenant and loop plays (D4); write `deployment/FR-300/S3` and `S4` in a Molecule scenario run from `packages/lagrange_host/test/lagrange_host/retired_tools_test.exs`; verify both and `mix lagrange.host.playbook --check`; oracle: a guard that compares patterns only to existing databases' exact names lets S3's `shop%` drop `shop`.
- [ ] 1.2 Remove each kind with its module (D3); write `deployment/FR-300/S1` in the same scenario; verify S1 including `changed=0` on the second converge; oracle: a profile removal by `replace` with a greedy regexp removes the account's other export line and fails S1's unchanged-lines check, and a unit removal that skips the existence check fails the second converge's `changed=0`.
- [ ] 1.3 Print the found items in check mode (D3); write `deployment/FR-300/S2`; verify it; oracle: a database task without `check_mode` support drops `shop_test_pawl_1` in S2.

## 2. Docs

- [ ] 2.1 Document `lagrange_retired_tools` with D1's example in `packages/lagrange_host/usage-rules/hosts.md`; verify the `host playbook` gate step and `mix precommit` pass. {tier: standard}
- [ ] 2.2 Add the rule to drop an entry once every host converged it, beside the example; verify the doc names it. {no-behavior: documentation} {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate remove-a-retired-tool-from-a-host --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
