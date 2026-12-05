## ADDED Requirements

### Requirement: `testing/FR-1337` - the kit build check compiles each environment in its own async module

The check of `testing/FR-928/S3` SHALL run as two `async: true` test modules of the ops tree, one per environment, each compiling the scratch product that depends on `lagrange_resource` into a build directory under its own temporary directory. The test-environment module SHALL assert that every kit module beam is in the package's test build; the production module SHALL assert that the package's production build holds its `.app` file and no `Lagrange.TestKit` beam. Together they SHALL assert every condition the single test of the base asserted.

#### Scenario: the production build holds none of the kit {#testing/FR-1337/S1}
- **GIVEN** `lagrange_resource`, whose test kit modules are `Lagrange.TestKit.Source` and `Lagrange.TestKit.PoolSize`
- **WHEN** the production module compiles the dependent scratch product in prod
- **THEN** neither beam, nor any `Elixir.Lagrange.TestKit*` beam, exists in its prod build of `lagrange_resource`, and `lagrange_resource.app` does

#### Scenario: the test build finds the kit {#testing/FR-1337/S2}
- **GIVEN** the same package
- **WHEN** the test-environment module compiles the scratch product in test
- **THEN** both beams exist in its test build of `lagrange_resource`

#### Scenario: the two environments compile apart {#testing/FR-1337/S3}
- **GIVEN** the ops test tree
- **WHEN** an ops test reads the two modules
- **THEN** each is `async: true`, compiles one environment only, and sets `MIX_BUILD_PATH` under its own `tmp_dir`

### Requirement: `testing/FR-1338` - the one-compile race check keeps its runs across async modules

The check of `testing/FR-1229/S3` SHALL keep at least 20 stale-protocol runs of eight shards each, split over `async: true` test modules of at most five runs each, each on the fixture project in its own temporary directory. One module of five runs SHALL run in every gate that selects it; the other modules SHALL carry the `:repeat` tier tag, which `mix test.affected` and `prepush` hold back and `mix test.tiers` runs. Every run SHALL assert what a run of the base asserted: the lane run returns `:ok`, the shard output holds no `File.Error` and no `Error loading module`, and every consolidated protocol keeps the time the first shard to start gave it. The broken-directory check of `testing/FR-1229/S4` SHALL keep its own test.

#### Scenario: the runs add up to the base's {#testing/FR-1338/S1}
- **GIVEN** the split modules of the gatehouse tree
- **WHEN** an ops test reads their run counts
- **THEN** they sum to at least 20, no module holds more than five, each module is `async: true`, and exactly one module has no `:repeat` tag

#### Scenario: runs side by side keep their output apart {#testing/FR-1338/S2}
- **GIVEN** two lane runs of the split check started at once from two `Task`s of one node, each on its own fixture root and each naming its shards with a prefix of its own
- **WHEN** each `Task` reads the shell lines of its lane run
- **THEN** no line names a shard of the other run, and both runs pass every assertion of `testing/FR-1229/S3`
