## MODIFIED Requirements

### Requirement: `testing/FR-056` — a product reaches the kit through the readers its runtime already has, and a `:prod` build carries none of it

A product SHALL use the kit by declaring only its own repo, endpoint, kept
tables and ports. A product's config, environment, time and port lookups
SHALL go through readers in the runtime package it already depends on. A
reader SHALL consult the test's overlay only when the product's test
configuration turns that on at compile time, and this SHALL hold for a
framework reader compiled as the product's dependency as for one the
product compiles itself. Otherwise a reader SHALL be the plain call it
replaces. A kit case SHALL refuse to start, naming the setting to add,
when a reader the product depends on was compiled without the overlay.

A port fake SHALL be checked against the port's behaviour when it is
bound. An expected call count SHALL be verified when the test ends.

The builder's existing kit callers SHALL resolve to the package without
changing their `use` or `import` lines, and no copy of a moved helper SHALL
remain.

#### Scenario: a second product uses every entry async {#testing/FR-056/S1}
- **GIVEN** a fixture product with its own repo, endpoint, one port and a scheduled job, depending on the kit and on `axonn_app`
- **WHEN** its suite, which uses every surface entry with `async: true`, runs twice in a row
- **THEN** both runs pass, and no test in it writes the node's config, environment or clock

#### Scenario: an expectation is verified at exit {#testing/FR-056/S2}
- **GIVEN** a test that calls `expect_port(:mailer, fun, 2)` and calls the port once
- **WHEN** the test ends
- **THEN** it fails naming the port, the expected count and the actual count

#### Scenario: a fake that breaks the behaviour is refused when bound {#testing/FR-056/S3}
- **GIVEN** a fake module missing one callback of the port's behaviour
- **WHEN** a test binds it with `stub_port/2`
- **THEN** the bind raises naming the missing callback

#### Scenario: no overlay in production {#testing/FR-056/S4}
- **WHEN** `axonn_app` and the umbrella are compiled for `:prod`
- **THEN** no reader module references the kit or an overlay lookup, and each reader's compiled body is the plain call it replaces

#### Scenario: the builder's callers moved with no copy left {#testing/FR-056/S5}
- **WHEN** the builder's and the packages' test support are searched for a module the kit defines
- **THEN** none is defined there, and every `use Axonn.DataCase` and `with_config/2` caller compiles against the kit

#### Scenario: a framework reader built as a product's dependency sees the overlay {#testing/FR-056/S6}
- **GIVEN** a fixture product that depends on `lagrange_resource` and `lagrange_test_kit` by path with no `env:`, and whose test config turns the switch on
- **WHEN** an async test sets a key with `with_config/2` and a `Task` it started reads the key through `Lagrange.Config.get_env/3`
- **THEN** the `Task` reads the test's value, and with the switch off the product's first `use LagrangeTestKit.DataCase` fails naming `config :lagrange_resource, test_kit: true`
