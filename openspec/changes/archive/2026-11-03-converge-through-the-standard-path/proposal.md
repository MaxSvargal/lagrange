# Converge through the standard path

## Why

A product's first converge on a shared host needed a host variable, a separate script to compare the release environment, and a reading of Ansible's log to tell whether `--check` found anything. Each is a step only the person who hit it knows. The platform should carry them, the same for every product.

## What Changes

- The provisioner role name a product declares in `names` reaches the host playbook. No host variable is needed.
- `mix host.converge --check` names every release-environment conflict at once and each name a converge would change, with what decides it and no value.
- `mix host.converge --check` exits non-zero when a read-back really failed or a refusal stopped the run, and names what it could not prove.
- `mix host.status` reports the product's readiness unit.
- A check on a fresh host no longer hangs on an empty crypt secret, and no longer counts the serving account's read-back against a host the `accounts` role has not reached.
- The `registry` role, which nothing imports, is deleted.

## Impact

- `lagrange_host`: `LagrangeHost.Playbook.derive/7`, the `lagrange_check` callback, `LagrangeHost.CheckReport`, the `platform`, `backups`, `accounts`, `alerting`, `confinement` and `toolchain` roles, `lagrange-status`.
- `lagrange_kernel`: `mix lagrange.host.playbook` passes the table's provisioner role.
- `lagrange_hosting`: the `registry` role leaves its manifest. Its `lagrange_provisioner_role` becomes the table's value at the next `mix lagrange.host.playbook`.
- A product opts in at its next pin: declare `provisioner_role` in `names`, run `mix lagrange.host.playbook`, and delete the host variable.
