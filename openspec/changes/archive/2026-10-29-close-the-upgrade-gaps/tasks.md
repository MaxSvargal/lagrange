## 1. The rename

- [x] 1.1 Uppercase framework names, balanced-brace Jinja, `.j2`/`.ini` and `axonn-lima` in the product's Ansible tree. Verify: test keyed `platform/FR-080/S3`; oracle: the rewritten playbook, template and Molecule file.
  - Decided 2026-10-29: only framework names move: the host variables, the `SERVE`/`BUILD`/`CUTOVER` `USER`/`HOME` accounts, the Caddy names, `RELEASE_COMMIT`, the pin keys of the product's and the framework's `services.env`, and an `AXONN_` directly before `[` (a regex character class). Any other `AXONN_` name is the product's; that also keeps the escrow keys (`AXONN_SANDBOX_*`).
  - Decided 2026-10-29: the Jinja match is a recursive PCRE over `{{ }}` that skips quoted strings and nests `{ }`, plus `{% %}` blocks.

## 2. The layout and the prose

- [x] 2.1 Each package's `ash_domains` row comes from the packages the product reaches per environment. Verify: test keyed `platform/FR-079/S5`; oracle: the test and prod configs after the upgrade.
  - Decided 2026-10-29: the graph is read from the checkout's `packages/*/mix.exs`; an `optional: true` dep is skipped and an `only:` dep counts only in its environments. The value is the package's own `config/config.exs`.
- [x] 2.2 `Wiring.prose_findings/1` and the upgrade's notice. Verify: test keyed `platform/FR-079/S6`; oracle: the findings and the unchanged README.
  - Decided 2026-10-29: prose is `.md`, `.yml`, `.yaml`, `.txt` and `#` comments in `.ex`/`.exs`; `openspec/changes/` and `CHANGELOG.md` are history and are skipped.

## 3. One statement of the pins

- [x] 3.1 The generated `extensions.yml` reads the framework's `services.env` with the product's merged over it. Verify: tests keyed `deployment/FR-053/S1` and `S2`; oracle: `ansible-playbook` printing the converged values.
  - Decided 2026-10-29: the variables go in the generated playbook's `group_vars`, which outrank the inventory's, so Reelsberry's `inventory/group_vars/all/services.yml` is dead after adoption. The framework file is `LAGRANGE_SERVICES_FILE` (set by `host.converge` from `LAGRANGE_PATH`), else `<repo>/deps/lagrange/services.env`.
- [x] 3.2 `LagrangeTestKit.ServicePin` merges the two files. Verify: test keyed `deployment/FR-053/S2` in `database_image_test.exs`.
- [x] 3.3 The upgrade drops identical lines, removes a file left with no pin and names overrides. Verify: test keyed `deployment/FR-053/S3`.
  - Decided 2026-10-29: the step is keyed `close-the-upgrade-gaps`, which git cannot place, so it runs on every upgrade; it is idempotent.

## 4. The generated playbook

- [x] 4.1 The upgrade adds the host playbook check to the precommit gate of a product with a generated `site.yml`. Verify: test keyed `deployment/FR-095/S6`.
- [x] 4.2 `mix lagrange.upgrade` runs `mix lagrange.host.playbook` before `mix precommit`. Verify: test keyed `deployment/FR-095/S7`.
- [x] 4.3 `pg-upgrade.sh` refuses a missing playbook before anything; the Molecule scenario installs the one it names. Verify: tests keyed `deployment/FR-095/S8`.
  - Decided 2026-10-29: the check sits in `pg-upgrade.sh` too, not only in the scenario: a host without the deployed tree used to fail after the clusters were upgraded.

## 5. The release and the host packages

- [x] 5.1 `release.sh build` ships the `priv` of every package with `priv/ansible/roles`. Verify: test keyed `deployment/FR-083/S4`; oracle: the staged release tree.
  - Decided 2026-10-29: the packages are the siblings of the script's own package, so the list follows the checkout and is never a literal.
- [x] 5.2 `deployment/FR-083` and `FR-084` enter the spec. Verify: tests keyed `deployment/FR-083/S1`–`S3` (S2 now has `ops/test/gates/host_package_test.exs`) and `deployment/FR-084/S1`.
- [x] 5.3 `lagrange_gen.prewarm.lock` mounts `lagrange_hosting`'s `prewarm-build.sh`. Verify: `lagrange_gen_prewarm_lock_test.exs`, "the build runs the hosting package's prewarm script".

## 6. Boot and names

- [x] 6.1 `leaves_out` in the `extensions` section. Verify: test keyed `platform/FR-072/S12`.
  - Decided 2026-10-29: the upgrade does not register billing for a product that left it out, since Reelsberry opts out on purpose; the product names it under `leaves_out` instead.
- [x] 6.2 `AXONN_DB_SUPERUSER`/`SUPERPASS` are frozen `AXONN_DB_*` names everywhere: `lagrange_resource` no longer reads a `LAGRANGE_` form, and the host CHANGELOG's rename table no longer lists them.

## 7. Adoption notes

- Reelsberry: run `mix lagrange.upgrade`; delete `ops/ansible/inventory/group_vars/all/services.yml`; add `leaves_out([Lagrange.Billing.Extension])` to its `extensions` section; reword the prose lines the upgrade lists.
- axonn: run `mix lagrange.upgrade`; point `docker/.env` at `deps/lagrange/services.env`, with a second `--env-file services.env` while overrides remain; `isolation.sh` sources the framework file and then the product's; `services.outdated` reads `LagrangeTestKit.ServicePin.read!/1`.
- Both: the upgrade strips the `services.env` lines equal to the framework's and prints the overrides it keeps.
