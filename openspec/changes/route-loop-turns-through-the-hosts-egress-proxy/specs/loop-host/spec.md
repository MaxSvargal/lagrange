## ADDED Requirements

### Requirement: `deployment/FR-2206` - a loop host's egress proxy is a host inventory value the toolchain gives every command it runs

When the host's inventory sets `lagrange_loop_egress_proxy` to a proxy URL,
the toolchain role SHALL write `HTTPS_PROXY` and `HTTP_PROXY` with that URL,
and `NO_PROXY` with `lagrange_loop_no_proxy` (default
`localhost,127.0.0.1,::1`), into the `[env]` table of the mise config
`lagrange_mise_config` names. Every command `lagrange-as` runs under the
pinned toolchain, the loop's agent turns and its sign-in and egress check
(`coding-loop/FR-2136`) included, then reaches the outside through it. The
variable SHALL be the one place a proxy is set for the loop; with it unset
or empty the config SHALL hold no proxy line. No repository default SHALL
name a proxy URL.

#### Scenario: the inventory's proxy is the turn environment's {#deployment/FR-2206/S1}
- **WHEN** the toolchain's mise config is rendered with `lagrange_loop_egress_proxy: http://127.0.0.1:7897`
- **THEN** its `[env]` holds `HTTPS_PROXY` and `HTTP_PROXY` with that URL and `NO_PROXY = "localhost,127.0.0.1,::1"`
- **AND** a `lagrange_loop_no_proxy` the inventory sets replaces the default list

#### Scenario: a host without the variable gets no proxy line {#deployment/FR-2206/S2}
- **WHEN** the mise config is rendered without `lagrange_loop_egress_proxy`
- **THEN** it holds no proxy variable and keeps its other `[env]` entries

### Requirement: `deployment/FR-2207` - the steward's clones read the mirror over the pack protocol

Each clone the `loop_host` role makes for the steward from a mirror (its own
checkout and each other repository's) SHALL run `git clone --no-local`, so
git reads the mirror over the pack protocol and never walks its `objects/`
directory, where a push of another account may leave a quarantine directory
(`objects/tmp_objdir-incoming-*`, mode 0700) the steward cannot open.

#### Scenario: a mirror holding another account's push quarantine is still cloned {#deployment/FR-2207/S1}
- **GIVEN** a mirror on `main` whose `objects/` holds a quarantine directory the cloning user cannot open, so a local clone of it fails
- **WHEN** the steward's checkout is missing and the role clones it, and when each clone task's flags clone the mirror
- **THEN** the clone succeeds on `main` and holds the mirror's files
