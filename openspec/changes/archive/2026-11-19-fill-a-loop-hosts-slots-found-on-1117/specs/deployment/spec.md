## ADDED Requirements

### Requirement: `deployment/FR-423` - a nightly runs the tiers only where the product defines them

A `--nightly` run of `lagrange-prepush` SHALL run `mix test.tiers` after `mix
prepush` only when `mix help test.tiers` exits 0 in the seat clone. Otherwise
it SHALL write `tiers: none defined` to the run's log and the note of its
verdict row, and the run SHALL exit with the exit of `mix prepush`.

#### Scenario: a product without tiers is green on a green tree {#deployment/FR-423/S1}
- **GIVEN** a product whose `mix help test.tiers` exits 1 and whose `mix prepush` exits 0
- **WHEN** `lagrange-prepush REPO main SHA --nightly` runs
- **THEN** the run exits 0, runs no `mix test.tiers`, and its log holds `tiers: none defined`

#### Scenario: a product with tiers runs them {#deployment/FR-423/S2}
- **GIVEN** a product whose `mix help test.tiers` exits 0 and whose `mix test.tiers` exits 1
- **WHEN** the same nightly runs
- **THEN** `mix test.tiers` runs after `mix prepush` and the run exits 1

### Requirement: `deployment/FR-424` - the pinned browser is a command on every turn account's PATH

`lagrange-browser` SHALL link the full chromium of the pinned Playwright
revision as `chromium` in `ACCOUNT_HOME/.local/bin`, for the loop owner and
each pool user that runs turns, run as that account, and SHALL print
`failed:` with exit 1 when the linked binary does not run `--version`. The
loop and gate units SHALL carry `ACCOUNT_HOME/.local/bin` on their PATH.

#### Scenario: the link is written {#deployment/FR-424/S1}
- **GIVEN** a complete pinned chromium in the account's cache and no `~/.local/bin/chromium`
- **WHEN** `lagrange-browser` runs for that account
- **THEN** `~/.local/bin/chromium` links to the pinned binary and `chromium --version` exits 0

#### Scenario: a broken binary is named {#deployment/FR-424/S2}
- **GIVEN** a pinned chromium whose `--version` exits non-zero
- **WHEN** `lagrange-browser` runs
- **THEN** it prints `failed:` naming the binary and exits 1

#### Scenario: a pool user gets its own {#deployment/FR-424/S3}
- **GIVEN** a pool user that runs turns and has no browser cache
- **WHEN** the role converges
- **THEN** that user's cache holds the pinned browsers and its `~/.local/bin/chromium` runs
