## Context

See proposal.md, Why. The relevant surfaces today:

- **Manifests.** `LagrangeHost.Playbook` reads each package's `priv/ansible/roles/roles.exs` and the product's. It reads the keys `extension`, `roles`, `parts`, `products`, `host`, `tenant`, `loop`, `vars` and `edge`. It writes `site.yml` and `group_vars/all/extensions.yml`. Playbook `group_vars/all` beats inventory `group_vars/all`, so a default that a product may override belongs in a role's `defaults/`, not in `vars:`.
- **The cutover grant.** `accounts/templates/cutover.sudoers.j2` lists, per slot, `setup@` start and the `<p>@` start, stop, stop `--no-block`, enable and disable. It also lists the backup-before-setup start, the `<p>.service` operations, three restarts, and the caddy reload when the host is not a tenant.
- **The probe.** `release.sh probe_sandbox` runs `systemctl_as_deploy start "$PRODUCT-probe@$idle.service"`, which is `sudo -n /usr/bin/systemctl`. It is skipped when the unit is absent.
  - lagrange_hosting's `builder_platform` role installs `product-probe@.service.j2`.
  - The unit runs as the serve account with `lagrange_platform_hardening`.
  - `ExecStart=` is `unshare --user --map-auto --map-root-user -- <slot bin> eval Lagrange.Hosting.SandboxProbe.run()`.
  - `ExecStopPost=+/usr/local/bin/<p>-sandbox-launch record %i` appends the verdict to `/var/log/<p>/probes.log`, reading `SERVICE_RESULT`.
- **The release env.** The `platform` role renders `release.env.j2`, which is the product's `lagrange_release_env_template` passed through `lagrange_env_overlap`. The default template is `""`. Axonn's 68-line `axonn.env.j2` is mostly framework lines: `DATABASE_URL`, `LAGRANGE_TENANT_DB_*`, the sandbox toolchain, storage, `PLATFORM_UPSTREAM`, objects and ports.
- **Inventory.** Axonn's and Reelsberry's `inventory/group_vars/all/{budget,main,slots,toolchain}.yml` hold values the roles have no defaults for. `requirements.yml` is already optional: `LagrangeHost.Tools.ensure_dir` returns `:none` without it, and the package installs its own collections. `ansible.cfg`'s `roles_path` is redundant because the host tasks set `ANSIBLE_ROLES_PATH`. `tools.pin` is required: `LagrangeHost.ansible_core/2` raises without one, although the package ships `priv/ansible/tools.pin`.
- **Plays.** `loop:` already yields a play (`deployment/FR-247`), and `LagrangeHost.Inventory.plays/2` picks `:host`, `:tenant` or `:loop`. Axonn's `gateway.yml` and `ci.yml` are hand-written.
- **Dev services.** `lagrange_test_kit` runs tmpfs Postgres and Garage containers for suites only. Axonn's `docker/compose.dev.yml` and `compose.platform.yml` run the dev ones on 5434, 9002 and 9003 from the `services.env` images. Reelsberry's `config/dev.exs` expects 5434 and has no compose of its own.

## Goals / Non-Goals

**Goals:**
- Every host file Axonn and Reelsberry both carry, and that names nothing product-specific, comes from the framework.
- The probe grant is rendered by the platform from hosting's declaration, as narrow as the operation `release.sh` runs.

**Non-Goals:** a general privilege API, and moving the probe out of `release.sh`.

## Decisions

### D1. `cutover:` lists unit operations, filled per product and slot

A manifest entry is a string `"<verb> <unit>"`.
- `%{product}` is the product.
- `%{slot}` expands to each of `a` and `b`.

`LagrangeHost.Playbook` collects the entries in manifest order into `lagrange_cutover_operations` (in `extensions.yml`). `cutover.sudoers.j2` appends them to its list after filling the placeholders. The Playbook refuses an entry on any of these grounds:
- its verb is not one of `start`, `stop`, `stop --no-block`, `restart`, `reload`, `enable` or `disable`;
- its unit does not begin with `%{product}`, or does not end in `.service`;
- it holds a shell metacharacter or a wildcard.

lagrange_hosting declares exactly `start %{product}-probe@%{slot}.service`, the call `release.sh` makes.

Alternatives rejected:
- *The template hard-codes the probe line when hosting is registered.* lagrange_host would then name a package's unit, against `deployment/FR-276`.
- *A polkit rule granting the cutover account `start` on the probe unit.* polkit holds the same authority as the sudoers line. It adds a second policy store, a JavaScript rule file and a `systemctl` without `sudo` that `release.sh` would have to call differently. More moving parts, same grant.
- *Run the probe from hosting's `before_cutover` step, as root, so no grant is needed.* The probe's place inside `activate` would then split across two scripts: after the idle slot's setup, with the retry on the other slot. Other extensions would still have nowhere to declare their own unit operations.

### D2. The probe's record step keeps root; the probe itself stays unprivileged

The owner asked for rootless where possible.
- **The probe:** already rootless. It runs as the serve account inside `unshare --user --map-root-user`, under the hardening lines, and this change keeps it so.
- **The `+` on `ExecStopPost`:** examined under task 1.3, and it stays. The record's target, `probes.log`, cannot be owned by the serve account without losing what makes it worth reading.
  - The probe unit runs as the serve account.
  - `release.sh state`, `lagrange-status` and the alerting `product-alert` read `probes.log` as the host's verdict on whether sandboxes launch.
  - A serve-owned log would let the code under test write its own "ok" row.
  - `ProtectSystem=full` leaves `/var/log` writable, so nothing else stops it.
- **The root step is narrow.** It is one fixed script, given the instance name, reading `SERVICE_RESULT` that systemd sets.

Alternative kept for later: an `OnSuccess=`/`OnFailure=` recorder unit running as a separate non-root account that owns the log. It is rootless and keeps integrity. It adds an account and two units for one append, so it waits until another root step on the host makes a recorder account pay for itself.

### D3. Inventory defaults live in role defaults

`budget.yml`'s fractions go to the defaults of the role that reads them: `databases` the cluster sizes and connections, `confinement` the memory and sandbox limits, `sandbox_databases` the pooler sizes. A name more than one role reads (the total memory, the platform and tenant floors, the tenant connection ceiling) goes to `host_context`, the one role every host-fact reader depends on, so no name is defaulted twice.

The other defaults:
- `lagrange_memtotal_mb` defaults to `ansible_facts['memtotal_mb']`.
- `lagrange_pg_version_default` defaults to the major of `lagrange_postgres_version`.
- `lagrange_wireguard_enabled` defaults to `false`.
- `lagrange_restart_services` defaults to `true`.
- `lagrange_default_slot_table` defaults to `a: 4000/4370` and `b: 4100/4470`.
- The toolchain role derives `lagrange_mise_config: /etc/<p>/mise.toml` and `lagrange_mise_data: /opt/<p>/mise`, plus the apt keyring and list paths.
- Hosting's `gateway` role reads `lagrange_accounts.gateway` when the inventory has it, else names the account `<p>-gw` with home `/var/lib/<p>-gw`. `lagrange_accounts` itself stays whole, so a product's other account entries stay.

`LagrangeHost.ansible_core/2` reads the product's `ops/ansible/tools.pin`, else the package's.

Alternative rejected: put the defaults in `extensions.yml`. Playbook `group_vars/all` outranks the inventory's, so a product could no longer override them.

### D4. `release_env:` fragments render before the product's template

`release.env.j2` concatenates the kernel's fragment, each registered extension's `release_env:` template in manifest order, then `lagrange_release_env_template` when set. It passes the whole through `lagrange_env_overlap` as today. A later line for the same name wins, so the product can still override. The fragments use only variables the roles define.

Alternative rejected: a variable per extension that the product's template includes. The product would keep a template whose only job is to include the framework's.

### D5. `gateway:` and `ci:` are plays like `loop:`

- `gateway:` takes `link:` (roles on `platform:gateway`) and `roles:` (roles on `gateway`), each by name or as `{name, tasks_from}`.
- lagrange_host declares `link: ["wireguard"]` and `roles: ~w(access base firewall)`.
- lagrange_hosting declares `link: [{"gateway", "platform_key"}]` (run on `platform` when `lagrange_wireguard_enabled`) and `roles: ["gateway"]`.
- `ci:` names roles for hosts in group `ci`. lagrange_host ships a `ci` role that includes `accounts`, registers runners through the framework's `/usr/local/bin/lagrange-as` (Axonn's role calls the legacy `/usr/local/bin/axonn-as`), installs the GitLab runner units, and creates the CI cluster through the `databases` role's `detect_version` and cluster tasks.
- A play is emitted only when a manifest names it and the inventory has the group.
- Migration for Axonn: Axonn deletes `ops/ansible/roles/ci/`, `ops/ansible/ci.yml`, `ops/ci/env.sh` and the `source ops/ci/env.sh` line in its CI file (SCR-001, accepted by the operator 2026-11-21).

### D6. `mix host.lint` runs ansible-lint over the converge's roles

The task sets `ANSIBLE_ROLES_PATH` and the collections path exactly as `mix host.converge` does. It generates the playbook into a temporary directory and runs `ansible-lint` on it, with the product's `.ansible-lint` when present. Shell scripts are linted by gatehouse's `shellcheck` step (`ship-a-product-gate-preset`), not here.

### D7. Dev services: a compose file in the kernel, run by a mix task

`priv/services/compose.yml` declares Postgres on `127.0.0.1:${LAGRANGE_DB_PORT:-5434}` with a named volume, and Garage on 9002 and 9003. `mix lagrange.services.up` and `down` run `docker compose` with the kernel's file and `--env-file` set to the merged `services.env` (the framework's, then the product's).

Alternative rejected: reuse `lagrange_test_kit`'s containers. They run on tmpfs, stop themselves when idle and exist only in test.

### D8. `mix host.env.example` writes from the name table

It derives the rows the Playbook already passes as `variables` (`deployment/FR-122`). It writes one `NAME=` line per variable, grouped by extension, with `# required in prod` above the required ones. A product adds `.env.example` under gatehouse's `registries` `env: [template: ".env.example"]` to keep it current.

### Reuse record

- `LagrangeHost.Playbook`'s manifest order and `loop:` play builder: reused for `cutover:`, `release_env:`, `gateway:` and `ci:`.
- `lagrange_env_overlap` and the name table rows (`deployment/FR-122`): reused for fragments and the env example.
- The package's `priv/ansible/tools.pin`: the fallback pin.
- The `databases` role's `detect_version` and cluster tasks: the CI cluster.

### Enforcement

- `FR-277` by `cutover_sudoers_test.exs`, which renders the template with fixture manifests and runs `visudo -c` when present.
- `FR-278` by `inventory_defaults_test.exs`, which converges `--check` against an inventory holding only `product.yml` and `hosts.yml`.
- `FR-279` by `release_env_test.exs`.
- `FR-280` by Playbook tests over fixture manifests.
- `FR-281`, `FR-282` and `FR-283` by their task tests.

## Risks / Trade-offs

- [A declared cutover entry widens sudo for every product with that extension] → The verb and prefix rules bound it. The rendered file is reviewed in the package's test, and the only entry this change adds is the operation `release.sh` already runs.
- [Defaults move under a product that sets the same names] → Inventory still wins over role defaults, so nothing changes until the product deletes its copy.
- [Fragments change the env file's line order] → `lagrange_env_overlap` already compares by name. The test asserts the rendered set for Axonn's current values.

## Migration Plan

1. Land after `lagrange-hosting-owns-its-gateway`.
2. Axonn and Reelsberry take the pin, converge, and confirm `sudo -l -U <p>-deploy` lists the probe start.
3. They then delete the files proposal.md lists, one product change each, converging `--check` after each.
4. Rollback: re-pin. The product files are restored from git.
