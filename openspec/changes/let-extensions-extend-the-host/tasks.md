## 0. Owner decision (answered)

The probe grant. Owner, 2026-11-09, chat: "Yes, be rootless if possible and necessary, anyway platform must handle this." The platform renders the grant from hosting's manifest, scoped to `systemctl start` on the templated probe unit. The probe stays unprivileged, and the record step's root is examined in 1.3. No owner question remains open.

## 1. Cutover unit operations

- [x] 1.1 Read `cutover:` in `LagrangeHost.Playbook` into `lagrange_cutover_operations`, with design D1's refusals. Verify `deployment/FR-277/S2` in `playbook_test.exs`. Oracle: `restart *.service` is accepted without the rule.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/playbook.ex -- drop the `%{product}` prefix check from `cutover_entry!/2` (named, not run: no-checks mode)
  Caught-by: packages/lagrange_host/test/playbook_test.exs -- "a broad cutover entry is refused, naming the manifest and the entry"
- [ ] 1.2 Render the declared operations in `cutover.sudoers.j2`, and declare `start %{product}-probe@%{slot}.service` in lagrange_hosting's `roles.exs`. Verify `deployment/FR-277/S1` in `cutover_sudoers_test.exs` (`visudo -c` when installed). Oracle: without hosting's entry, `release.sh probe_sandbox` under `sudo -n` fails in the cohost molecule scenario. {tier: standard}
- [x] 1.3 Drop the `+` from `ExecStopPost=+/usr/local/bin/<p>-sandbox-launch record %i` only if `probes.log` can be owned by the serve account without letting the probed unit write its own verdict. Expected outcome per design D2: it cannot, so keep the `+` and assert in `probe_unit_test.exs` that `ExecStart` runs as the serve account under `unshare --user` and that only the record step is privileged. Oracle: removing `User=` or the `unshare` prefix fails the test.
  Outcome: the `+` stays (design D2); the unit template is unchanged and the test pins it.
  Fault-injection: packages/lagrange_hosting/priv/ansible/roles/builder_platform/templates/product-probe@.service.j2 -- drop the `unshare --user` prefix (named, not run: no-checks mode)
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/probe_unit_test.exs -- "the probe runs as the serve account in a user namespace"

## 2. Inventory defaults

- [x] 2.1 Move the budget, slot, toolchain, memory, Postgres-version, wireguard and restart defaults into role defaults (design D3), and default the gateway account in hosting's `gateway` role. Verify `deployment/FR-278/S1` and `S2` in `inventory_defaults_test.exs` and `gateway_account_default_test.exs`; the `site_cohost` scenario converges on these defaults with no budget, slot or toolchain file in its inventory.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/host_context/defaults/main.yml -- slot `b` port_base 4100 to 4101
  Caught-by: packages/lagrange_host/test/inventory_defaults_test.exs -- "an inventory naming only the product gets the slots, paths and budget"
- [x] 2.2 Fall back to the package's `tools.pin` in `LagrangeHost.ansible_core/2`. Verified by "a product with no pin file runs the package's Ansible" in `lagrange_host_test.exs`.
  Fault-injection: packages/lagrange_host/lib/lagrange_host.ex -- `ansible_core/2` reads only the product's pin
  Caught-by: packages/lagrange_host/test/lagrange_host_test.exs -- "a product with no pin file runs the package's Ansible"
- [x] 2.3 Generate the framework's own secrets (`SECRET_KEY_BASE`, `RELEASE_COOKIE`, `PLATFORM_DB_PASSWORD`, the Garage RPC secret and object keys) from a list the roles that read them declare, so a product's `lagrange_generated_secrets` holds only its own. Verify with the `site_cohost` scenario after its fixture drops `secrets.yml`. Oracle: the scenario fails on Garage's RPC secret when the objects role declares none.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/accounts/defaults/main.yml -- dropped the GARAGE_RPC_SECRET row from lagrange_framework_secrets
  Caught-by: packages/lagrange_host/test/generated_secrets_refusal_test.exs -- "a product whose table names none of the framework secrets still gets them"

## 3. Release-env fragments

- [x] 3.1 Read `release_env:` and render the kernel, extension and product fragments in `release.env.j2`. Move the framework lines of a product template into the kernel's, storage's and hosting's fragments. Verify `deployment/FR-279/S1` and `S2` in `release_env_test.exs`, with Axonn's current values as a fixture. Oracle: with only the product template, S1 lacks `DATABASE_URL`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/roles.exs -- drop `release_env:` from the kernel's manifest (named, not run: no-checks mode)
  Caught-by: packages/lagrange_host/test/release_env_test.exs -- "a product without its own template gets the framework's lines"

## 4. Plays

- [x] 4.1 Read `gateway:` and emit the link and gateway plays; declare them in lagrange_host's and hosting's manifests. Verify `deployment/FR-280/S1`. Oracle: the generated play diffs from Axonn's `gateway.yml` in role order.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/playbook.ex -- `declared_groups/2` skips `:gateway` (named, not run: no-checks mode)
  Caught-by: packages/lagrange_host/test/playbook_test.exs -- "the gateway plays come from the kernel's and hosting's manifests"
- [x] 4.2 Ship the `ci` role (accounts include, `lagrange-as`, runner units, CI cluster) and read `ci:`. The runner config sets `LAGRANGE_DB_HOST`, `LAGRANGE_DB_PORT` and `LAGRANGE_DB_SUPERUSER` in `environment`, and a `pre_build_script` exports `LAGRANGE_DB_SUPERPASS` from the build account's superpass file; the deploy grant is the accounts role's `cutover.sudoers.j2`. Verify `deployment/FR-280/S2` and a `ci` molecule `--check` that renders the runner config with those keys. Oracle: the play appears for a product with no `ci:`; a job script with no `source` line reaches the cluster in the molecule run.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/playbook.ex -- `declared_groups/2` drops the product-only condition for `:ci` (named, not run: no-checks mode)
  Caught-by: packages/lagrange_host/test/playbook_test.exs -- "an inventory with a ci group gets no CI play unless the product names its roles"; the runner keys by packages/lagrange_host/test/ci_runner_config_test.exs. No `ci` molecule scenario was added: it needs the Lima VM.

## 5. Tooling

- [x] 5.1 Add `mix host.lint` (design D6). Verify `deployment/FR-281/S1` with a fixture role. Oracle: a run with the default roles path misses the product role.
  Fault-injection: packages/lagrange_host/lib/lagrange_host.ex -- `lint/2` drops the converge's `ANSIBLE_ROLES_PATH` (named, not run: no-checks mode)
  Caught-by: packages/lagrange_host/test/host_lint_test.exs -- "a bare command in a product role fails the lint, naming its file and line"
- [x] 5.2 Add `priv/services/compose.yml` and `mix lagrange.services.up` and `down` to the kernel. Verify `deployment/FR-282/S1` (tagged `:docker`). Oracle: without `--env-file`, the image is unpinned.
  Fault-injection: packages/lagrange_kernel/lib/mix/tasks/lagrange.services.up.ex -- `command/2` drops `--env-file` (named, not run: no-checks mode)
  Caught-by: packages/lagrange_kernel/test/mix/tasks/services_up_test.exs -- "PostgreSQL comes from the pinned image on 127.0.0.1:5434" (`docker compose config`; the `mix ecto.create` half of S1 is not automated)
- [x] 5.3 Add `mix host.env.example` (design D8). Verify `deployment/FR-283/S1`. Oracle: a hand-kept list misses the fixture's new key.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/names.ex -- `env_example/1` drops the `# required in prod` line (named, not run: no-checks mode)
  Caught-by: packages/lagrange_kernel/test/lagrange/product/host_env_example_test.exs -- "a new required variable appears under its extension, marked required in prod"

## 6. Gates

- [ ] 6.1 `mix precommit`, the `lagrange_host`, `lagrange_hosting` and `lagrange_kernel` suites, and `mix openspec.check` are green.

## 7. Products (operator, after the pin)

- [ ] 7.1 Axonn: delete `ci/templates/axonn-deploy.j2`, `gateway.yml`, `ci.yml`, `requirements.yml`, `ansible.cfg`, the defaulted `group_vars`, the framework lines of `axonn.env.j2`, the compose files and `axonn.env.example`. Reduce `ops/caddy/Caddyfile` to global options. Verify `mix host.converge --check` is empty, and `sudo -l -U axonn-deploy` lists the probe start.
- [ ] 7.2 Reelsberry: the same deletions. Verify `mix host.converge --check`.
