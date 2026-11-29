## ADDED Requirements

### Requirement: `testing/FR-1464` — payments read a test's configuration in a product's test build

Every read of the `:lagrange_payments` application environment in `lagrange_payments`'s `lib` SHALL go through `LagrangePayments.Config.get_env/2`. Every in-repo path dependency on a Lagrange runtime package SHALL carry `env: Mix.env()`, so that payments is compiled in the environment of the project that depends on it. `mix lagrange_kernel.upgrade` SHALL add `env: Mix.env()` to a product's dependency on a Lagrange runtime package that lacks it.

#### Scenario: two async tests each read their own provider settings {#testing/FR-1464/S1}
- **GIVEN** two `async: true` tests that call `with_config(:lagrange_payments, yookassa: ...)` with different shop ids
- **WHEN** each creates a YooKassa payment through `LagrangePayments.Provider`
- **THEN** each request carries its own test's shop id, and the node's `:lagrange_payments` environment is unchanged

#### Scenario: no payments read bypasses the reader {#testing/FR-1464/S2}
- **GIVEN** a `lagrange_payments` `lib` file outside `config.ex` and `lib/mix/` that calls `Application.get_env(:lagrange_payments, :fake)`
- **WHEN** the payments suite runs
- **THEN** a test fails naming the file and the line

#### Scenario: a runtime dependency without the environment option {#testing/FR-1464/S3}
- **GIVEN** a package `mix.exs` that declares `{:lagrange_payments, path: "../lagrange_payments"}`
- **WHEN** the kernel suite runs
- **THEN** a test fails naming the `mix.exs`, the line and `lagrange_payments`

#### Scenario: the upgrade adds the option {#testing/FR-1464/S4}
- **GIVEN** a fixture product whose `mix.exs` declares `lagrange_payments` by path without `env:`, and `lagrange_kernel` with `env: Mix.env()`
- **WHEN** `mix lagrange_kernel.upgrade` runs over it
- **THEN** the `lagrange_payments` declaration gains `env: Mix.env()`, and the `lagrange_kernel` declaration is unchanged

### Requirement: `testing/FR-1465` — a test lends itself to a running process

`LagrangeTestKit.Owner.allow(pid_or_name, owner \\ self())` SHALL make `LagrangeTestKit.Owner.lookup/0` return `owner` in that process, and in the processes it starts, until `owner` exits. Every reader that resolves through `LagrangeTestKit.Owner.chain/0`, `LagrangeTestKit.Config`'s overrides among them, SHALL then read `owner`'s values there. `allow/2` SHALL also allow the process on each repo of the loaded applications' `:ecto_repos` on which `owner` holds a sandbox connection, and SHALL skip a repo on which it holds none. At `owner`'s exit the process SHALL be released and SHALL NOT be stopped. A process another live test holds SHALL be lent once that test exits. When it is still held after the timeout, `allow/2` SHALL raise naming both tests.

#### Scenario: a lent process reads its test's configuration {#testing/FR-1465/S1}
- **GIVEN** a named `GenServer` started before the tests, and two `async: true` tests that each set the same key to different values with `with_config/2`
- **WHEN** one test calls `allow/2` on it and asks it to read the key
- **THEN** the process returns that test's value, and a read in the other test's own process returns the other value

#### Scenario: the process is released at the test's exit {#testing/FR-1465/S2}
- **GIVEN** a process lent to a test that set a key
- **WHEN** the test exits and the process reads the key
- **THEN** the process is alive and reads the node's value

#### Scenario: a held process waits, then raises {#testing/FR-1465/S3}
- **GIVEN** a process lent to a live test
- **WHEN** a second test calls `allow(pid, self(), timeout: 50)` and the first test outlives the timeout
- **THEN** the call raises an `ArgumentError` naming both tests; had the first test exited within the timeout, the call would have lent the process to the second

#### Scenario: a lent process queries inside its test's sandbox {#testing/FR-1465/S4}
- **GIVEN** a test that checked out a sandbox connection on the kit's test repo and inserted a row, and a named `GenServer` started before the tests
- **WHEN** the test calls `allow/2` on it, with no `Ecto.Adapters.SQL.Sandbox.allow/3` call, and asks it to read the row
- **THEN** the process returns the row; a repo the test checked nothing out on is skipped without an error
