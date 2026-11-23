## 1. Deploy request (`deployment/FR-1496`)

- [ ] 1.1 Write `deployment/FR-1496/S1` and `S2` first in `packages/lagrange_host/test/loop_host_deploy_after_landing_test.exs`, over a local bare mirror and a fake deploy command, red on the base. Then add the `land: deploy:` key to the config check, the request write in the mirror's `post-receive`, and the path unit and oneshot of the loop host role, following the canary's request file (`deployment/FR-418`). Oracle: a hook that runs the deploy inline keeps S1 red (the hook returns after the deploy). {tokens: 80000}
  Verify: `mix test --include local_play packages/lagrange_host/test/loop_host_deploy_after_landing_test.exs` passes, red on the base.
  Fault-injection: the green-prepush lookup answers true for every tree
  Caught-by: deployment/FR-1496/S2

## 2. Person step

- [ ] 2.1 {no-behavior: a person step} Put a deploy key for the product's production host on the CI host for the loop account, then set Axonn's `land: [deploy: [host: "axonn-prod"]]` and converge 217. {tokens: 2000}

## 3. Gates

- [ ] 3.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
