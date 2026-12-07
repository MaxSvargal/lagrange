## Context

`mix host.deploy` builds its ssh target from the inventory's
`ansible_user`. On a product host that account is the admin, so a CI host
holding its key holds root. The no-root deploy path (`deployment/FR-1499`,
`FR-1500`) already serves a person in the deployers group; the CI host
needs the same, with no change to the product's inventory, which the
admin's converge keeps using.

## Decisions

- One environment variable, `LAGRANGE_SSH_USER`, read where the ssh
  target is built (`LagrangeHost.Inventory`), so every remote step of a
  deploy (push, build, cutover, status, logs, health) uses the same
  account. An inventory variable was rejected: the inventory is the
  admin's, and its converge needs root.
- The loop host role writes it into the deploy service only, so the
  loop's other units and a person's shell are unaffected.

## Forward review

### Related changes

- `deploy-a-products-main-after-its-green-landing`: its task 2.1 (the CI
  host's key) is done through this change's task 2.1.

### Options

Two-way door: one variable, empty by default.

### Load and time budget

None: one environment read per resolve.

### Complexity

O(1).

### Resource bounds

None new.

### Recursion and re-entry

n/a.

### Failure and degraded mode

A deployer with no root takes the existing no-root path: the converge is
named for the admin and the deploy goes on.

### Security and tenancy

Narrows access: the CI host's key reaches only the product's build and
cutover accounts through the deployers group, not root.

### Public interface

Environment variable `LAGRANGE_SSH_USER`, role variable
`lagrange_loop_deploy_ssh_user`. Compatible: unset keeps today's target.

### Observability

The deploy log names the ssh target; a no-root deploy says the converge
was left to the admin.

### Second and third step

A stage host takes the same account through its deployers sudo rule.

### Grounding

`packages/lagrange_host/lib/lagrange_host/inventory.ex:60-131`,
`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-deploy.service.j2`,
`packages/lagrange_host/priv/bin/deploy.sh:129-134`.
