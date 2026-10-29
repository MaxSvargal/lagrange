## Why

Adopting the upgrade in Reelsberry and axonn left gaps the upgrade did not
close. The rename missed uppercase framework names in Ansible files, `{` and `}`
inside a Jinja expression, `.j2` and `.ini` files and the Molecule instance
name. The layout rewrite dropped the observability domains that a package
reaches only in test. Prose that names `lagrange.exs` went unreported. Each
product kept its own full copy of the framework's `services.env`. A generated
host playbook went stale after a pin bump with nothing to catch it. A deployed
release carried the host package's roles but no other package's. The prewarm
lock task read a script from a product path. `pg-upgrade.sh` failed only after
it had upgraded the clusters when the playbook was missing. The boot warned
about a default extension that a product leaves out on purpose.

## What Changes

- The rename moves the framework's uppercase names in `ops/ansible` (`.yml`,
  `.yaml`, `.j2`, `.ini`): host variables, account names, Caddy names,
  `RELEASE_COMMIT`, the pin keys and an `AXONN_[` regex prefix. `AXONN_DB_*`,
  `AXONN_AI_*`, `AXONN_SECRET_KEY_BASE`, `AXONN_PREVIEW_FRAME_ANCESTORS`, the
  escrow keys and the product's own names stay. The Jinja match takes balanced
  braces and `{% %}` blocks. `axonn-lima` becomes `lagrange-lima`.
- The layout upgrade derives each package's `ash_domains` row from the
  packages the product reaches per environment, read from the checkout's
  `packages/*/mix.exs` and the package's own config.
- `Lagrange.Product.Wiring.prose_findings/1` lists each prose line naming
  `lagrange.exs` by file and line. The upgrade prints them as a notice. They
  do not block, and the upgrade never rewrites them.
- The framework's `services.env` is the one statement of the pins. A product's
  file is optional and holds overrides only. The generated
  `extensions.yml` reads both. The upgrade drops identical lines, removes a
  file left with no pin and names each override. `LagrangeTestKit.ServicePin`
  merges the two.
- The upgrade adds the host playbook check to a product's precommit gate when
  its `site.yml` is generated. `mix lagrange.upgrade` reruns
  `mix lagrange.host.playbook` before the gate.
- `release.sh build` copies the `priv` of every package that ships
  `priv/ansible/roles` into `packages/<pkg>/priv`.
- `lagrange_gen.prewarm.lock` mounts `lagrange_hosting`'s `prewarm-build.sh`.
- `pg-upgrade.sh` refuses a missing playbook before it touches a cluster. The
  Molecule scenario installs the playbook it names.
- An `extensions` section's `leaves_out` names default extensions the product
  omits on purpose, and the boot does not warn about them.
- `AXONN_DB_SUPERUSER` and `AXONN_DB_SUPERPASS` stay frozen: `lagrange_resource`
  stops reading a `LAGRANGE_` form first, and the host CHANGELOG no longer
  claims one.

## Non-Goals

- Rewriting prose. Whoever reads it rewords it.
- Moving product-side consumers of `services.env` (compose, isolation
  scripts). Their adoption notes are in `tasks.md`.
