## ADDED Requirements

### Requirement: `deployment/FR-300` - a host converge removes a retired tool's leftovers

A converge SHALL remove, for each retired tool the host's vars list,
exactly the directories and files, per-account home paths, shell
profile lines, systemd units and timers, and databases matching the
listed patterns that the entry names, and nothing else; a second
converge SHALL report no change. In check mode the converge SHALL list
each item it would remove and SHALL remove nothing. A converge SHALL
stop before removing anything when an entry names a path outside the
allowed roots, or a database pattern that matches a database the
inventory declares for a product, naming the entry and the item.

#### Scenario: a retired tool's leftovers are removed once {#deployment/FR-300/S1}
- **GIVEN** a host with `/opt/pawl`, a link `~/.local/bin/pawl` and a profile line `export PAWL_HOME=/opt/pawl` in two accounts' homes, a timer `pawl-gc.timer`, databases `shop_test_pawl_1` and `shop_test_pawl_2`, and vars listing tool `pawl` with those items and the pattern `%_pawl_%`
- **WHEN** the host is converged twice
- **THEN** after the first converge none of those items exist and every other line of the two profiles is unchanged, and the second converge reports `changed=0`

#### Scenario: check mode lists and keeps {#deployment/FR-300/S2}
- **GIVEN** the host and vars of S1
- **WHEN** the host is converged in check mode
- **THEN** the output names each item of S1, and every item still exists

#### Scenario: a pattern that would take a product's database {#deployment/FR-300/S3}
- **GIVEN** vars listing tool `old` with the database pattern `shop%`, and an inventory that declares the database `shop` for product `shop`
- **WHEN** the host is converged
- **THEN** the converge stops before removing anything, naming `old`, `shop%` and `shop`, and `shop` and every item of `old` still exist

#### Scenario: a path outside the allowed roots {#deployment/FR-300/S4}
- **GIVEN** vars listing tool `old` with the directory `/etc`
- **WHEN** the host is converged
- **THEN** the converge stops before removing anything, naming `old` and `/etc`
