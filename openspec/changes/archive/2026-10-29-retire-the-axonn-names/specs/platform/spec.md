## ADDED Requirements

### Requirement: `platform/FR-080` — a pin bump rewrites the product's old framework names

`mix lagrange.upgrade` across the commit that retires the `axonn` names
SHALL rewrite the product's framework-owned names to their `lagrange`
names: the `services.env` keys, the `axonn_*` variables under
its Ansible tree, the host script variables in its host env files, the
release-commit variable in `mix.exs` and the Caddyfile's framework
variables. It SHALL leave the generated-app variables (`AXONN_DB_*`,
`AXONN_AI_*`) and a product's own names unchanged, and change nothing on
a product that already holds the new names.

#### Scenario: one upgrade moves the product's copy {#platform/FR-080/S1}
- **WHEN** the kernel's upgrader runs over a product whose `services.env` sets `AXONN_POSTGRES_VERSION` and whose inventory sets `axonn_release_name`
- **THEN** they read `LAGRANGE_POSTGRES_VERSION` and `lagrange_release_name`, and `AXONN_DB_HOST` is unchanged

#### Scenario: a second run changes nothing {#platform/FR-080/S2}
- **WHEN** the upgrader runs again over the rewritten product
- **THEN** no file changes
