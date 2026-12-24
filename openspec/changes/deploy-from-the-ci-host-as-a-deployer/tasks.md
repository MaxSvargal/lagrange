## 1. The deploy's ssh account (`deployment/FR-2223`)

- [ ] 1.1 Write `deployment/FR-2223/S1` and `S2` first in `packages/lagrange_host/test/host_deploy_ssh_user_test.exs`, red on the base: S1 over a temporary product root with a one-host inventory and `mix host.deploy --dry-run --json`, S2 rendering `roles/loop_host/templates/lagrange-deploy.service.j2` the way the role's other template tests do. Then make `LagrangeHost.Inventory` take `LAGRANGE_SSH_USER` over `ansible_user` when it is set and not empty, add `lagrange_loop_deploy_ssh_user: ""` to the loop host role's defaults and the `Environment=` line to the template under `{% if %}`. {tokens: 40000} {tier: standard}
  Verify: `mix test packages/lagrange_host/test/host_deploy_ssh_user_test.exs` passes, red on the base.

## 2. Person step

- [ ] 2.1 {no-behavior: a person step} On the product host, add the CI host's deploy account to the product's deployers group with the CI host's loop key; set `lagrange_loop_deploy_ssh_user` in the CI host's loop settings and converge it. {tokens: 2000} {tier: standard}

## 3. Gates

- [ ] 3.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
