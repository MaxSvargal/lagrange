## ADDED Requirements

### Requirement: `testing/FR-939` — one laws suite derives the tests of every kit a declaration implies

A law kit SHALL be a module implementing `LagrangeTestKit.Law`, whose
callback returns, for a resource, the laws its declarations imply (an
empty list when none), each a name and a test body. Kits SHALL be found by
that behaviour among the modules of the app and its dependencies. A test
module that uses `LagrangeTestKit.Laws` with a list of domains SHALL
register one test per law every kit returns for every resource in those
domains, keyed `law:<kit>:<module>/<law>`, with per-kit options passed by
the kit's name. A kit that raises while listing its laws SHALL fail
compilation naming the kit and the module.

#### Scenario: a new guard gets its race without a new test file {#testing/FR-939/S1}
- **GIVEN** a domain walked by a laws suite and a resource in it with one `RequireState` guard
- **WHEN** a second guarded action is added to the resource and the suite compiles
- **THEN** the suite holds a test keyed `law:transitions:<resource>/<action>` for the new action, and it runs eight callers with one winner

#### Scenario: a product's own kit is found {#testing/FR-939/S2}
- **GIVEN** a product module implementing `LagrangeTestKit.Law` that returns laws for a resource in a walked domain
- **WHEN** the suite compiles
- **THEN** the kit's laws for that resource are registered as tests keyed by the kit

### Requirement: `testing/FR-940` — a declaration no laws suite walks is reported

The test form check SHALL list every resource some kit returns laws for
that belongs to a domain no laws suite of its app walks.
Each app's count SHALL have a ceiling that only goes down.

#### Scenario: an unwalked guarded resource over the ceiling is refused {#testing/FR-940/S1}
- **WHEN** an app at its ceiling adds a domain with a guarded resource and no laws suite walks it
- **THEN** the form check fails naming the resource, the kit and the app's count and ceiling

### Requirement: `testing/FR-941` — a laws suite is a framework form, and the transitions kit ships

A test file that uses `LagrangeTestKit.Laws` SHALL be classified as a laws
suite for `testing/FR-011` and SHALL not count as hand-written. The
transitions kit SHALL be compiled into `lagrange_resource` for a product
that depends on it only in test, without `env:` on the dependency.

#### Scenario: a product reaches the transitions kit {#testing/FR-941/S1}
- **GIVEN** a product depending on `lagrange_resource` with no `env:` option and a laws suite over a guarded resource
- **WHEN** the product's tests run
- **THEN** the derived race runs and the file is classified as a laws suite
