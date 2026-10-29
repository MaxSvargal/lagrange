# Changelog

## Unreleased

- The generated `lagrange_pin` reads a `services.env` line with trailing
  blanks as the framework's readers do; `LagrangeHost.Playbook.pin_line/0`
  is the one pattern (`deployment/FR-053`).
- The generated `extensions.yml` sets `lagrange_pin` and one `lagrange_<pin>`
  per framework pin, from the framework's `services.env` with the product's
  merged over it; `host.converge` exports `LAGRANGE_SERVICES_FILE`
  (`deployment/FR-053`).
- `release.sh build` ships the `priv` of every package with Ansible roles at
  `packages/<package>/priv` (`deployment/FR-083`).
- `pg-upgrade.sh` refuses a playbook that is not installed before it changes
  anything (`deployment/FR-095`).

### Breaking

- The framework-owned `axonn` names are `lagrange` names (`deployment/FR-099`).
  Until 2026-12-31 an inventory, host script or `services.env` under the old
  names still works, with one line naming the new ones; `mix lagrange.upgrade`
  rewrites the product's copy (`platform/FR-080`).

  | Old | New | Owner |
  |---|---|---|
  | `axonn_*` inventory and role variables | `lagrange_*` | framework |
  | `axonn_slot_table` | `lagrange_default_slot_table` | framework |
  | `AXONN_<x>` host script variables (`ROOT`, `RELEASE`, `PRODUCT_ENV`, `PLAYBOOK`, `DEPLOY_*`, `KEEP_*`, `READY_*`, `*_USER`, `*_HOME`, ...) | `LAGRANGE_<x>` | framework |
  | `AXONN_<pin>` in `services.env` | `LAGRANGE_<pin>` | framework |
  | `AXONN_RELEASE_COMMIT` | `LAGRANGE_RELEASE_COMMIT` (both exported) | framework |
  | `AXONN_ASK_*`, `AXONN_*_UPSTREAM`, `AXONN_TLS_ISSUER`, `AXONN_BASE_DOMAIN` in `caddy.env` | `LAGRANGE_*` (both written) | framework |
  | `AXONN_TEST_*`, `AXONN_OBJECTS_*` in package test configs | `LAGRANGE_*`, read first | framework |
  | `/run/axonn-deploy`, `axonn.slice`, `axonn-build.slice`, `axonn-probe@`, the `axonn-deploy` log tag, `Axonn.Release.setup()` | from `lagrange_product`: `<product>-deploy`, `<product>.slice`, `<product>-probe@`, `<Product>.Release` (`lagrange_release_module`) | product |
  | `/var/backups/axonn/postgres`, `~/.local/state/axonn`, `axonn-molecule-host` | `/var/backups/lagrange/postgres`, `~/.local/state/lagrange`, `lagrange-molecule-host` | framework |
  | `__axonn_*` example hooks, `window.__axonn*` | `__lagrange_*`, `window.__lagrange*` | framework |

  Unchanged: `AXONN_DB_*`, `AXONN_AI_*`, `AXONN_SECRET_KEY_BASE`,
  `AXONN_PREVIEW_FRAME_ANCESTORS`, the persisted and cross-boundary names
  `ops/baselines/old_names.tsv` lists, and the escrow keys.
