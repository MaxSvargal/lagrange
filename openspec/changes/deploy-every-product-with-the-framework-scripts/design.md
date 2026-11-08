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

### D2. Move Axonn's two extra steps into the framework's `deploy.sh`

- The pre-build converge runs `site.yml --tags <release-read roles>` from the product's `ops/ansible`, with the Ansible pin read through `pins.sh`.
- The roles come from the product's host declaration (`ops/host.exs`, a new `release_roles:` key). The default is `browser, sandbox_prewarm, tenant_storage, accounts_env, toolchain`, which is today's Axonn list.
- The browser-inputs check moves as is. A product without a browser role skips it.

Alternative: `mix host.deploy` runs `mix host.converge --tags …` before sending the bundle. Rejected, because Axonn converges from the commit being deployed. That keeps a converge and its build on the same tree, and the bundle is what carries the tree to the host.

### D3. The deploy upgrades the gateway between build and cutover

After the build and before `release.sh activate`, `deploy.sh --host` compares wire versions (`gateway_compatible`) between the built release and the gateway `current` points at. When they share none, it runs `gateway-switch.sh` under the lock it already holds. `deploy-lock.sh` gets a re-entrant `deploy_held` check, so the switch does not try to take the lock again.

A deploy where the wire versions are compatible never restarts the gateway, as today.

Alternative: switch the gateway on every deploy whose lock moved ex_sandbox. Rejected, because a restart relaunches every sandbox, and a compatible gateway does not need one.

### D4. A package test reads `host_command`'s script map

The test enumerates the scripts `host_command/2,3` and the mix tasks run directly, and asserts each file in `priv/bin` has the executable bit set. Sourced files are excluded by name: the map is the source of truth, not a glob.

### D5. The tenant budget preflight

`roles/databases/tasks/preflight.yml` gets one assertion:

`lagrange_sandbox_ceiling * lagrange_pgb_sandbox_pool_size + lagrange_tenant_reserved_connections <= lagrange_tenant_max_connections`

- `lagrange_sandbox_ceiling` defaults to 64, the gateway's `max_sandboxes`.
- `lagrange_pgb_sandbox_pool_size` defaults to 2. It is written as `pool_size=` on each sandbox database line that `sandbox_databases` renders.

With the 2026-11-08 staging numbers: 64 × 2 + 10 = 138 ≤ 180.

Alternative: one global server cap in pgbouncer. Rejected, because pgbouncer has no global server cap, only per database and per user.

### D6. The health check's client node takes its own port

The `rpc` client inherits the release's `ERL_DIST_PORT` or `inet_dist_listen_min/max` from `env.sh`. Task 6.1 confirms which. `host-health.sh` then unsets or overrides it for the client, so the client binds an ephemeral port.

If 6.1 finds a different cause, the requirement still holds and only the fix changes.

### Reuse record

- `priv/bin/gateway.sh` (`gateway_id`, `gateway_compatible`): reused for D3's wire check.
- `priv/bin/pins.sh`: reused for D2's Ansible pin. Axonn's `lagrange-pin.sh` is not adopted; the framework's `deploy.sh` already checks the pin at lines 75–85.
- `priv/bin/probe-capabilities.sh`: replaces Axonn's `probe.sh` unchanged.
- `priv/bin/deploy-lock.sh`: reused; gains `deploy_held` for D3.
- `mix host.converge`: considered for D2 and rejected (see D2).
- Axonn's `ops/host/graders.sh`: becomes the framework's `priv/bin/graders.sh`, with the product read from `LAGRANGE_PRODUCT`. `mix host.graders` prefers a product's own `graders.sh`, the same rule as `deploy_script/2`.

### Enforcement

- `deployment/FR-266`, `FR-268` and `FR-272` are graded by shell-level tests in `packages/lagrange_host/test` that run the scripts against a temporary root, as `host_gateway_test.exs` does.
- `FR-269` is graded by D4's test.
- `FR-270` and `FR-271` are graded by `ansible-playbook --check` on the roles' fixtures, as `host_cohost_test.exs` does.
- `FR-267/S1` is graded by `host_command` tests on a fixture product with no `ops/host`.

## Risks / Trade-offs

- [The default pool of 2 makes a sandbox app wait on a burst] → pgbouncer queues in transaction mode; the gateway's ceiling, not the pool, bounds the host. Raise the pool together with `max_connections` within the memory preflight.
- [The pre-build converge lengthens every deploy by about a minute] → it is the same converge Axonn runs today; Reelsberry gains it.
- [A gateway switch inside the deploy relaunches every sandbox] → only when the wire versions are incompatible, which is exactly when the cutover would otherwise fail.

## Migration Plan

1. Land in Lagrange.
2. Axonn takes the pin, sets nothing (the defaults match), deletes `ops/host/*.sh`, and deploys with `mix host.deploy`. That is Axonn change `deploy-axonn-with-the-framework-scripts`.
3. Rollback: re-pin the previous Lagrange commit. Axonn's scripts come back with `git revert` of that Axonn change.
