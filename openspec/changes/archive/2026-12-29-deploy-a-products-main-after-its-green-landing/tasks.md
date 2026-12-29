## 1. Deploy request (`deployment/FR-1496`)

- [x] 1.1 Write `deployment/FR-1496/S1` and `S2` first in `packages/lagrange_host/test/loop_host_deploy_after_landing_test.exs`, over a local bare mirror and a fake deploy command, red on the base. Then add the `land: deploy:` key to the config check, the request write in the mirror's `post-receive`, and the path unit and oneshot of the loop host role, following the canary's request file (`deployment/FR-418`). Oracle: a hook that runs the deploy inline keeps S1 red (the hook returns after the deploy). {tokens: 80000}
  Verify: `mix test --include local_play packages/lagrange_host/test/loop_host_deploy_after_landing_test.exs` passes, red on the base.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-deploy -- the green-prepush lookup answers true for every tree
  Caught-by: packages/lagrange_host/test/loop_host_deploy_after_landing_test.exs -- deployment/FR-1496/S2
  Decision: the opt-in is read twice: the hook writes a request only when the landed `.gatehouse.exs` names `deploy:` (rows marked `prepush: true` get the hook), and `mix gatehouse.land.deploy_host` validates the key and prints the alias in the deploy clone.
  Decision: the notice is `lagrange_loop_deploy_notice`, a command given each result as one argument; unset, the result goes to the journal.

## 2. Person step

- [x] 2.1 {no-behavior: a person step} Put a deploy key for the product's production host on the CI host for the loop account, then set Axonn's `land: [deploy: [host: "axonn-prod"]]` and converge 217. {tokens: 2000} {tier: standard} {no-behavior: moved to adopt-finished-platform-changes-in-the-products}

## 3. Gates

- [x] 3.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000} {no-behavior: gate run only}
  Verify: `mix precommit` green on tree 2429758c4e96; `mix openspec.check` exits 0, its warnings in other changes and baselines.
