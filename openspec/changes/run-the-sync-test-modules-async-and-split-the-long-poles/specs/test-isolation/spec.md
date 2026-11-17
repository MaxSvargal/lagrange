## ADDED Requirements

### Requirement: `testing/FR-1333` - a gatehouse test seam is scoped to the test that sets it

`Gatehouse.Config` SHALL let a test set any of its override seams for itself alone. `Gatehouse.Config.override/1` SHALL return a scoped value in the process that set it and in every process whose `$callers` include that process, SHALL return it in a process the test lent its scope to, and SHALL NOT return it in any other process. A scoped value SHALL take precedence over the node-wide override of the same seam, which keeps its meaning for `async: false` modules. A scope SHALL end when the process that set it exits, leaving no entry behind.

#### Scenario: two async tests read their own root {#testing/FR-1333/S1}
- **GIVEN** two `async: true` tests that each scope `:root` to a directory of their own
- **WHEN** each reads `Gatehouse.Config.root/0` from a `Task` it started, while the other's scope is set
- **THEN** each reads its own directory, and the node-wide `:gatehouse, :overrides` env is unchanged

#### Scenario: a process outside the chain reads the node value until it is lent the scope {#testing/FR-1333/S2}
- **GIVEN** a test that scoped `:heavy_port` to 41001 while the node-wide override holds 42001, and a process it started with `spawn/1`
- **WHEN** that process reads `:heavy_port`, then the test lends it its scope and it reads again
- **THEN** it reads 42001 first and 41001 after the lend

#### Scenario: a scope ends with its test {#testing/FR-1333/S3}
- **GIVEN** a test process that scoped `:root` and has exited
- **WHEN** a process that carried it in `$callers` reads `:root`
- **THEN** it reads the node-wide value, and the scope table holds no entry for the exited process

#### Scenario: a scoped value wins over the node-wide one {#testing/FR-1333/S4}
- **GIVEN** a node-wide `:root` override and a test that scoped `:root` to another directory
- **WHEN** the test and an unrelated process each read `:root`
- **THEN** the test reads its scoped directory and the unrelated process the node-wide one

### Requirement: `testing/FR-1334` - a test's loopback ports are its own within the run

`Gatehouse.Ports.free_block/1` of the gatehouse test support SHALL hand out blocks of loopback ports from one allocator per node: a block handed to one caller SHALL NOT be handed to another caller of the same node during the run, and each port of a block SHALL have been free to listen on when it was handed out.

#### Scenario: concurrent callers get disjoint blocks {#testing/FR-1334/S1}
- **GIVEN** 50 processes of one node that ask at once for a block of 3 ports each
- **WHEN** every block is handed out
- **THEN** the 150 ports are pairwise distinct, and each could be listened on at hand-out

#### Scenario: a taken port is skipped {#testing/FR-1334/S2}
- **GIVEN** a socket of another process listening on the first port of the block the allocator would hand out next
- **WHEN** a caller asks for a block
- **THEN** the block it gets holds no port that socket listens on

### Requirement: `testing/FR-1335` - an in-process upgrade reads its product and tools from the calling test

The in-process entry of `Mix.Tasks.Lagrange.Upgrade` SHALL take the product directory as an option, defaulting to the working directory, SHALL read the product's files under that directory and start every command it spawns there, and SHALL resolve each spawned executable and each environment variable it reads or passes on (`PATH`, `MIX_ENV`, `LAGRANGE_PATH` and the `MIX_*` paths) through `Lagrange.Env` (`testing/FR-049`). It SHALL NOT change the node's working directory, Mix shell or OS environment.

#### Scenario: two async upgrades keep to their own products {#testing/FR-1335/S1}
- **GIVEN** two `async: true` tests that each run the upgrade in-process on a product directory of their own
- **WHEN** both run at once
- **THEN** each product's pin moves to its test's target and the other product is untouched, and the node's working directory is the same before and after

#### Scenario: a declared stub runs for its test only {#testing/FR-1335/S2}
- **GIVEN** two `async: true` tests that each declare a `PATH` with a stub `mix` of their own first, under `with_env/1`
- **WHEN** each runs the upgrade in-process
- **THEN** each stub logs only its own product directory, and the node's `PATH` is unchanged

#### Scenario: a declared variable reaches only its own test's commands {#testing/FR-1335/S3}
- **GIVEN** one test that declares `LAGRANGE_PATH` to a checkout and an async neighbour that declares it unset, each with a stub `mix` that logs the `LAGRANGE_PATH` it was started with
- **WHEN** each runs the upgrade in-process
- **THEN** the first test's stub logs the checkout and the neighbour's stub logs no value

### Requirement: `testing/FR-1336` - the serial module counts of gatehouse, lagrange_kernel and lagrange_gen fall to their targets

The serial module count that `Gatehouse.Tests.SuiteChecks.counts/1` reads SHALL be at most 24 for `packages/gatehouse`, at most 55 for `packages/lagrange_kernel` and at most 4 for `packages/lagrange_gen`. The `test.ceiling` of `packages/gatehouse` and of `packages/lagrange_gen` SHALL hold a `sync` row equal to its count. Every module of the three that stays `async: false` SHALL keep a `# Sync:` reason accepted under `testing/FR-081`.

#### Scenario: the counts meet their targets {#testing/FR-1336/S1}
- **GIVEN** the test trees of the three packages
- **WHEN** an ops test reads `Gatehouse.Tests.SuiteChecks.counts/1` for each
- **THEN** gatehouse reads at most 24, lagrange_kernel at most 55 and lagrange_gen at most 4, and the `sync` rows of gatehouse and lagrange_gen equal their counts

#### Scenario: a module turned back to serial is reported {#testing/FR-1336/S2}
- **GIVEN** a copy of the gatehouse test tree at its ceiling where one converted module is set back to `async: false` with an accepted reason
- **WHEN** the test check runs over the copy
- **THEN** it reports a finding naming the tree, the count and the ceiling
