## MODIFIED Requirements

### Requirement: `deployment/FR-255` - a loop checkout's own plugins are installed for its account and the probe names a missing skill

For each repository an account's row names, when the account's checkout holds
`.claude-plugin/marketplace.json`, the play SHALL, as the account, add the checkout as a
marketplace unless the account already knows it at that path, and SHALL install each plugin
the checkout's `.claude/settings.json` enables from that marketplace that is not installed.
When the marketplace was known at another path, the play SHALL point it at the checkout and
update the installed plugins, and SHALL update an installed plugin whose recorded commit differs from the checkout's `HEAD`. The task SHALL report changed only when it ran a command, and
under check mode SHALL run none. A command that fails SHALL NOT fail the play: the play SHALL
print a `warning:` naming the account, the repository and the error. `mix host.probe --loop`
SHALL print a `skill:<repository>` row per repository, `fail` when `lagrange-lane-protocol`
is neither under the checkout's `.claude/skills/`, nor in an installed plugin the checkout's
settings enable, nor among the pinned platform's skills the loop links into each slot
(`coding-loop/FR-10459`), and `ok` otherwise.

#### Scenario: the checkout becomes the marketplace and its plugin is installed {#deployment/FR-255/S1}
- **GIVEN** `dev1`'s checkout holds a marketplace and settings enabling one of its plugins, and the account knows no marketplace
- **WHEN** the loop play converges, and then converges again
- **THEN** the first adds the marketplace at the checkout and installs the plugin and reports changed, and the second runs no plugin command and reports no change; a checkout with no marketplace runs none, and `--check` runs none

#### Scenario: a moved checkout re-points the marketplace {#deployment/FR-255/S2}
- **GIVEN** `dev1` knows the marketplace at another path with the plugin installed
- **WHEN** the loop play converges
- **THEN** the marketplace points at the checkout and the plugin is updated, not installed again

#### Scenario: a failed plugin command is named {#deployment/FR-255/S3}
- **GIVEN** `claude plugin marketplace add` exits 1 for `dev1`
- **WHEN** the loop play converges
- **THEN** it exits 0 with a `warning:` naming `dev1`, the repository and the error, and the setup still runs

#### Scenario: the probe fails an account whose skill does not resolve {#deployment/FR-255/S4}
- **GIVEN** one account whose enabled plugin is installed and holds the skill, and another whose enabled plugin is not installed
- **WHEN** `mix host.probe --loop` runs
- **THEN** it prints an `ok` `skill:` row for the first and a `fail` row naming the next converge for the second

#### Scenario: a checkout that deleted its copy of the platform's skill {#deployment/FR-255/S5}
- **GIVEN** a checkout with no such skill under `.claude/skills/` and no enabled plugin, whose `deps/lagrange` ships it
- **WHEN** `mix host.probe --loop` runs
- **THEN** it prints an `ok` `skill:` row naming the package that holds the skill
