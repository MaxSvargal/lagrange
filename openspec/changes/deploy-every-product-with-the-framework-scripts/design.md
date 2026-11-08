## Context

The motivation is in proposal.md, under Why. Here is how a deploy runs today.

- `LagrangeHost.deploy_script/2` and `host_command/3` run the product's `ops/host/deploy.sh` when the product ships one, and `priv/bin/deploy.sh` otherwise (`deployment/FR-098`). The gateway, capability and health commands always run framework scripts (`host_command/2`). `mix host.graders` always runs the product's `ops/host/graders.sh`.
- Axonn's `deploy.sh` (264 lines) adds three things to the framework's:
  - in `--push`, an Ansible converge of `browser, sandbox_prewarm, tenant_storage, accounts_env, toolchain` before the build;
  - in `--host`, a check that the browser install's `.inputs` match the checkout;
  - a `--gateway` that replaces `current` with `mv -Tf`.
- Axonn's `probe.sh` and `lagrange-pin.sh` duplicate the framework's `probe-capabilities.sh` and `pins.sh`.
- `gateway-switch.sh` line 61 runs `mv -f current.new current`. When `current` is a link to a directory, `mv` follows it and drops `current.new` inside. On 2026-11-08 staging printed `switch to 1.12.1-aa991c7c96cb` and kept 1.10.0.
- `gateway-switch.sh` and `probe-capabilities.sh` were mode 100644 until d2ad5f30b. The other four non-executable files in `priv/bin` are sourced, not run.
- Staging, 2026-11-08 17:00 UTC:
  - the tenants cluster held 107 connections against `max_connections` 100;
  - each `sandbox_<uuid>` role held 5 idle server connections through pgbouncer (transaction mode, `default_pool_size` 20, `max_db_connections` 90 per database, `server_idle_timeout` 60);
  - new sandboxes failed with `remaining connection slots are reserved for roles with the SUPERUSER attribute`;
  - the inventory moved the cluster to 180.
- The cutover health check, `host-health.sh` line 80, runs `bin/<product> rpc` as the serving account. On 2026-11-08 it answered `Protocol 'inet_tcp': register/listen error: eaddrinuse` while the release served traffic.

## Goals / Non-Goals

**Goals:**
- One script per host action, owned by the framework. A product's `ops/host` becomes optional.
- Every failure from 2026-11-08 is caught before the serving release changes.

**Non-Goals:**
- Rewriting the scripts in Elixir.
- Pool sizing inside the sandbox app. The pgbouncer pool bounds what reaches the cluster, whatever the app asks for.

## Decisions

### D1. Replace the link with `rename(2)`, then read it back

`ln -sfn locked current.new`, then `rename(current.new, current)` through `perl -e`, the way `release.sh`'s `repoint` already swaps `deployed/current`; then compare `readlink current` with the locked id. A mismatch exits 1 before `systemctl restart`. `rename(2)` replaces the link itself whatever it points to, on Linux and on the macOS machines the suite runs on, where BSD `mv` has no `-T`.

Alternative: `ln -sfn locked current`. This is not atomic, and on some coreutils builds it has the same follow-the-link behaviour. Rejected.

### D2. A push deploy converges the roles tagged `runtime`

- `deploy.sh --push` runs `mix host.converge --host H -- --tags T` from the product checkout after it has refused a dirty tree, so the converge reads the commit being shipped (`deployment/FR-077`). A failed converge stops the deploy before the bundle is sent.
- `T` is `runtime` by default. `runtime` is the tag the manifests already give the roles a release reads: `browser` (lagrange_browser) and `sandbox_prewarm` (lagrange_hosting). The kernel's `toolchain` gains it, because the build reads the toolchain the commit pins. A product joins by tagging its own role `runtime` in `ops/ansible/roles/roles.exs`; nothing in `deploy.sh` names a role.
- `push_tags:` in `ops/host.exs`, which no code read until now, replaces `T` when it names any. It is the escape hatch, not the extension point.
- `mix host.deploy` passes `T` and the host name as `LAGRANGE_PUSH_TAGS` and `LAGRANGE_HOST`.

Axonn's browser-inputs check does not move. It guarded a converge that ran apart from the deploy; with the converge inside the push and fatal, the browser role rebuilds when its inputs change and the deploy cannot pass a failed one. A converge stamp was considered and dropped for the same reason.

Alternative: run the converge on the host from the pushed bundle. Rejected: Ansible runs from the operator's machine everywhere else, and the clean-tree check already ties the local checkout to the shipped commit.

### D3. Extensions declare deploy steps; lagrange_hosting declares the gateway upgrade

- A roles manifest may name `deploy: [before_cutover: [path, ...]]`, paths relative to the package (or, for the product's manifest, the product) root. This is the manifest the playbook is already derived from (`deployment/FR-095`), read the same way: kernel, registered extensions in registration order, libraries, product.
- `mix host.deploy` and `mix host.rollback` resolve the steps to paths inside the build checkout and pass them as `LAGRANGE_DEPLOY_STEPS`, one `phase path` per line.
- `deploy.sh --host`, after the build and before `release.sh activate`, runs each `before_cutover` step as root from the build checkout under the lock it holds, with `LAGRANGE_PRODUCT`, `LAGRANGE_RELEASE_DIR` (the release about to serve) and `LAGRANGE_DEPLOY_HELD` (the lock holder). The first step that exits non-zero stops the deploy; the serving release is untouched. `--rollback` runs the same steps for the release it switches back to.
- `deploy-lock.sh` honours `LAGRANGE_DEPLOY_HELD`: `deploy_begin` succeeds without taking the lock when the lock is held and names that holder, and refuses otherwise.
- lagrange_hosting declares `priv/bin/gateway-upgrade.sh`: when the release shares no wire version with the gateway `current` names (`gateway_compatible`), it runs the gateway switch with `LAGRANGE_GATEWAY_CLIENT` set to the release, so the switch's own check compares the release about to serve, then requires the gateway unit active. A compatible release restarts nothing.
- Only `before_cutover` exists. A phase is added when a step needs one.

The step reaches `gateway.sh` and `gateway-switch.sh` in lagrange_host through `LAGRANGE_HOST_BIN`, which `deploy.sh` exports. That seam goes away when the gateway's scripts move into lagrange_hosting (a separate change).

Alternative: `deploy.sh` compares wire versions and switches the gateway itself. Rejected: it makes lagrange_host know more of a package it does not own, and a third package with a cutover precondition would edit `deploy.sh` again.

Alternative: switch the gateway on every deploy whose lock moved ex_sandbox. Rejected, because a restart relaunches every sandbox, and a compatible gateway does not need one.

### D4. A package test reads `host_command`'s script map

The test enumerates the scripts `host_command/2,3` and the mix tasks run directly, and asserts each file in `priv/bin` has the executable bit set. Sourced files are excluded by name: the map is the source of truth, not a glob.

### D5. The tenant budget preflight

`lagrange_hosting`'s `sandbox_databases/tasks/preflight.yml` gets one assertion. The `databases` preflight already includes it through `lagrange_role_parts.databases`, so `lagrange_host` names no sandbox:

`lagrange_sandbox_ceiling * lagrange_pgb_sandbox_pool_size + lagrange_tenant_reserved_connections <= lagrange_tenant_max_connections`

- `lagrange_sandbox_ceiling` defaults to 64, the gateway's `max_sandboxes`.
- `lagrange_pgb_sandbox_pool_size` defaults to 2. It is written as `pool_size=` on each sandbox database line that `sandbox_databases` renders.

With the 2026-11-08 staging numbers: 64 × 2 + 10 = 138 ≤ 180.

Alternative: one global server cap in pgbouncer. Rejected, because pgbouncer has no global server cap, only per database and per user.

### D6. The health check's client node takes its own port

The `rpc` client inherits `inet_dist_listen_min/max` through `ERL_FLAGS` in the slot environment `host-health.sh` sources. Before `keep-the-slot-node-flags-out-of-rpc` (e32b6a199), `slot.env.j2` pinned the slot node's port there. The platform role rewrites the slot environment only under the `units` tag, and Axonn's deploy converge runs its `push_tags` alone, so a host converged before that commit keeps the pin. Task 6.1 reproduced it with a real release started on a slot environment carrying the old `ERL_FLAGS` line: `bin/<product> rpc` with the same environment answers `Protocol 'inet_tcp': register/listen error: eaddrinuse`, the staging message. A later `-kernel` flag does not override an earlier one (the first wins), so `host-health.sh` unsets `ERL_FLAGS` and `ERL_ZFLAGS`, the slot node's flags, before it runs the client, and the client binds an ephemeral port.

### Reuse record

- `priv/bin/gateway.sh` (`gateway_id`, `gateway_compatible`): reused by D3's hosting step.
- The `runtime` tag and `LagrangeHost.Playbook`'s manifest order: reused for D2 and D3.
- `push_tags:` and `mix host.converge`: reused for D2; `push_tags` had no reader.
- Axonn's `lagrange-pin.sh` is not adopted; the framework's `deploy.sh` already checks the pin.
- `priv/bin/probe-capabilities.sh`: replaces Axonn's `probe.sh` unchanged.
- `priv/bin/deploy-lock.sh`: reused; honours `LAGRANGE_DEPLOY_HELD` for D3.
- Axonn's `ops/host/graders.sh`: becomes the framework's `priv/bin/graders.sh`, with the product read from `LAGRANGE_PRODUCT`. `mix host.graders` prefers a product's own `graders.sh`, the same rule as `deploy_script/2`.

### Enforcement

- `deployment/FR-266`, `FR-268`, `FR-272` and `FR-273` are graded by shell-level tests in `packages/lagrange_host/test` that run the scripts against a temporary root, as `host_gateway_test.exs` does.
- `FR-269` is graded by D4's test.
- `FR-270` and `FR-271` are graded by `ansible-playbook --check` on the roles' fixtures, as `host_cohost_test.exs` does.
- `FR-267/S1` is graded by `host_command` tests on a fixture product with no `ops/host`; `FR-267/S2` and `S3` by `host_deploy_test.exs` with a stub `mix`.

## Risks / Trade-offs

- [The default pool of 2 makes a sandbox app wait on a burst] → pgbouncer queues in transaction mode; the gateway's ceiling, not the pool, bounds the host. Raise the pool together with `max_connections` within the memory preflight.
- [The pre-build converge lengthens every deploy by about a minute] → it is the converge Axonn runs today; Reelsberry gains it.
- [A deploy step runs as root from the build checkout] → the same trust `deploy.sh --host` already has; steps come only from manifests in the checkout, never from the inventory.
- [A gateway switch inside the deploy relaunches every sandbox] → only when the wire versions are incompatible, which is exactly when the cutover would otherwise fail.

## Migration Plan

1. Land in Lagrange.
2. Axonn takes the pin, tags its `tenant_storage` and `accounts_env` roles `runtime`, drops `push_tags`, deletes `ops/host/*.sh`, and deploys with `mix host.deploy`. That is Axonn change `deploy-axonn-with-the-framework-scripts`.
3. Rollback: re-pin the previous Lagrange commit. Axonn's scripts come back with `git revert` of that Axonn change.
