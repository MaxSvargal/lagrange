## ADDED Requirements

### Requirement: `platform/FR-322` — a hand-started child an extension contributes is reported with that extension

The shape findings SHALL report each child of a product's `Application` children list whose module an installed package's `default:` or `always:` extension returns from `children/1`. The finding SHALL name the file, the line, the child and the extension. It SHALL say whether the product's `extensions` section lists that extension. A recorded `departure` for the child SHALL NOT silence the finding unless the section names the extension under `leaves_out`. The finding SHALL NOT stop compilation, the boot or the upgrade.

#### Scenario: a kit child started by hand {#platform/FR-322/S1}
- **GIVEN** a fixture product whose web application starts `LagrangeWeb.IdentityAnnouncement`, records a departure for it, and whose `extensions` section does not list `LagrangeWeb.Extension`
- **WHEN** `Lagrange.Product.Wiring.findings/1` runs over it
- **THEN** one finding names the application file and line, `LagrangeWeb.IdentityAnnouncement` and `LagrangeWeb.Extension`, and says the section does not list the extension

#### Scenario: a kit left out on purpose {#platform/FR-322/S2}
- **GIVEN** the same product with `LagrangeWeb.Extension` under `leaves_out`
- **WHEN** `Lagrange.Product.Wiring.findings/1` runs over it
- **THEN** it reports nothing for `LagrangeWeb.IdentityAnnouncement`

### Requirement: `platform/FR-323` — the studio account backfill is an operator command

The kernel SHALL declare `operators.backfill_studio_accounts` as an operator command that runs `Lagrange.Operators.Commands.backfill_studio_accounts/0`, so that `mix lagrange.op` and `Lagrange.Platform.Release.op/2` run it and print its line.

#### Scenario: the backfill runs by name {#platform/FR-323/S1}
- **GIVEN** an operator with no studio account
- **WHEN** `mix lagrange.op operators.backfill_studio_accounts` runs
- **THEN** the operator has a studio account in the house tenant and the task prints the command's line
