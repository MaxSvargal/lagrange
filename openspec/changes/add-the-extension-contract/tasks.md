## 1. Contract

- [ ] 1.1 Add `Lagrange.Extension` and the `extensions` section with verifier and the default set. Verify: tests keyed `platform/FR-072/S3`, `S6`, `S7`; oracle: compile error text and started children.
- [ ] 1.2 Add `Lagrange.ModelAccess.Extension` and `Lagrange.Storage.Extension` (billing stays on the kernel lists until `register-billing-as-an-extension`); turn the platform services' and engine's `jobs/0` and `crontab/0` into callbacks; `children/3`, `oban_config/2` and the crontab fold over the registered set. Verify: tests keyed `platform/FR-072/S1`, `S2`; axonn's started children, queues and crons are equal before and after; oracle: the three lists.
- [ ] 1.3 Conflict, required-capability, `ash_domains` and `config_keys/0` (validated with `Spark.Options`) checks join the boot-check list. Verify: tests keyed `platform/FR-072/S4`, `S5`, `S8`, `S9`, `S10`; oracle: boot message and log text.
- [ ] 1.4 `ash_domains/0`, `migrations_path/0` and `tenant_content/0` callbacks; `platform_migrations.ex` and `tenancy/content.ex` read the registered set and fall back to the old keys for one pin. Verify: a product with only the old keys migrates and boots unchanged; oracle: the migration layer list.
- [ ] 1.5 `mix lagrange.gen.extension` scaffolds a package with the behaviour, CHANGELOG, usage rules and a spec namespace line. Verify: generator test compiles the generated package.
- [ ] 1.6 The kernel prefix starts `Lagrange.Observability`, which today axonn starts by hand (`application.ex:87`) and Reelsberry not at all. Verify: Reelsberry's application test sees `Lagrange.Observability.Supervisor` started once.

## 2. Routes

- [ ] 2.1 `lagrange_routes/0` mounts each extension's routes; the inbound-source route check joins boot checks. Verify: tests keyed `web-shell/FR-410/S1`, `S2`; oracle: route table and boot message.
- [ ] 2.2 Usage rules and README describe the contract; CHANGELOG Unreleased. Verify: `mix precommit` passes. {no-behavior: docs}
