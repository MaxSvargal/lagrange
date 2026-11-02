## Why

Standing a product up on a host and keeping it safe still takes steps an operator does by hand from a product's runbook. Each one is a platform gap. Every product would repeat them, and a step done by hand can be skipped.

- Escrow setup has no command, so each product creates its age keys and `.sops.yaml` by hand.
- `release.sh activate` runs setup, which migrates, with no backup first. The operator takes one by hand.
- A converge overwrites the release environment with no copy of the file a rollback needs.
- `product-restore`'s guard asks about `<product>.service`, while slots serve from `<product>@a` and `<product>@b`, so an in-place restore passes the guard under a serving release.
- The escrow keeps only names that look like secrets. A setting the operator wrote by hand, which no converge can regenerate, is lost on a new host.
- The changelog says the alert secrets are read under their `AXONN_` names until a date. The role stops on them.

## What Changes

- New `mix host.escrow_init` creates the two age keys outside the repository and writes `.sops.yaml`.
- `release.sh activate` dumps the product's database through `<product>-backup-before-setup.service` before setup, and fails closed.
- A rewrite of the release environment keeps `<product>.env.previous` until the overlap ends.
- `lagrange_backup_platform_units` replaces `lagrange_backup_platform_unit`, and the restore guard checks every product's slots.
- The escrow also captures the names in `lagrange_operator_settings`.
- The changelog line says what the role does.

## Impact

A product's runbook loses those steps. The cutover sudoers gains one line, so a host must converge before it deploys this release. A product that declares `lagrange_operator_settings` holds more keys in its escrow at the next `--tags escrow` run. Axonn's `docs/how-to/restore-the-platform.md` and its runbook belong to Axonn and stay out of this change.
