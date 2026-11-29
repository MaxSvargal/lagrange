## ADDED Requirements

### Requirement: `loop-host/FR-1547` - The loop host has the generator its tests run

When a row names no `phx_new` version, the toolchain role SHALL install `phx_new` at the Phoenix
version the product's `mix.lock` holds.

#### Scenario: A row with no version {#loop-host/FR-1547/S1}

- **WHEN** the role renders for a row with an empty `lagrange_phx_new_version` and a lock naming `phoenix` 1.8.17
- **THEN** it installs `phx_new-1.8.17`

### Requirement: `loop-host/FR-1548` - A gate runs under its pins when mise holds them

When a gate's preflight finds only `mise.toml` pin gaps and an installed `mise` holds every pin,
the gate SHALL rerun itself once under `mise exec` and SHALL NOT exit 75 for them.

#### Scenario: A shell outside mise {#loop-host/FR-1548/S1}

- **WHEN** `mix prepush` starts with erlang, node and jq off their pins and `mise` holds them
- **THEN** the prepush reruns under `mise exec` and its steps run

### Requirement: `loop-host/FR-1549` - The deps refresh settles the lock

The loop's dependency refresh SHALL run `mix deps.get` again while the previous run changed
`mix.lock`, at most three runs, and SHALL report a lock still changing after the third.

#### Scenario: A dependency changes its own requirements {#loop-host/FR-1549/S1}

- **WHEN** the first `mix deps.get` changes `mix.lock`
- **THEN** a second run follows, and the refresh ends when a run leaves the lock unchanged

### Requirement: `loop-host/FR-1550` - The 217 loop host uses its capacity

The 217 host row SHALL set two heavy seats and four slots per product, with each heavy run's memory
bound unchanged, and the converge SHALL record a day of memory peaks in the row.

#### Scenario: The row renders {#loop-host/FR-1550/S1}

- **WHEN** the loop_host role renders the 217 row
- **THEN** `GATEHOUSE_HOST_HEAVY_RUNS=2` and `slots: 4` are written
