## ADDED Requirements

Reason (`testing/FR-931`): a declaration that implies a test has no way to
say so, and a new derived kit is a new entry point a product must find.

### Requirement: `testing/FR-1010` — one laws suite derives the tests of every kit a declaration implies

A law kit SHALL be a module implementing `LagrangeTestKit.Law`, whose
callback returns, for a resource, the laws its declarations imply (an
empty list when none), each a name and a test body. Kits SHALL be found by
that behaviour among the modules of the app and its dependencies. A test
module that uses `LagrangeTestKit.Laws` with a list of domains SHALL
register one test per law every kit returns for every resource in those
domains, keyed `law:<kit>:<module>/<law>`, with per-kit options passed by
the kit's name. A kit that raises while listing its laws SHALL fail
compilation naming the kit and the module.

#### Scenario: a new guard gets its race without a new test file {#testing/FR-1010/S1}
- **GIVEN** a domain walked by a laws suite and a resource in it with one `RequireState` guard
- **WHEN** a second guarded action is added to the resource and the suite compiles
- **THEN** the suite holds a test keyed `law:transitions:<resource>/<action>` for the new action, and it runs eight callers with one winner

#### Scenario: a product's own kit is found {#testing/FR-1010/S2}
- **GIVEN** a product module implementing `LagrangeTestKit.Law` that returns laws for a resource in a walked domain
- **WHEN** the suite compiles
- **THEN** the kit's laws for that resource are registered as tests keyed by the kit

### Requirement: `testing/FR-1011` — a declaration no laws suite walks is reported

The test form check SHALL list every resource some kit returns laws for
that belongs to a domain no laws suite of its app walks.
Each app's count SHALL have a ceiling that only goes down.

#### Scenario: an unwalked guarded resource over the ceiling is reported {#testing/FR-1011/S1}
- **WHEN** an app at its ceiling adds a domain with a guarded resource and no laws suite walks it
- **THEN** the form check ends `warned` and names the resource, the kit and the app's count and ceiling, as `testing/FR-059` reports every ceiling

### Requirement: `testing/FR-1012` — a laws suite is a framework form, and the transitions kit ships

A test file that uses `LagrangeTestKit.Laws` SHALL be classified as a laws
suite for `testing/FR-011` and SHALL not count as hand-written. The
transitions kit SHALL ship in `lagrange_resource`'s `test_kit/`
(`testing/FR-928`), reach a product's test build, and stay out of its
release.

#### Scenario: a product reaches the transitions kit {#testing/FR-1012/S1}
- **GIVEN** a product depending on `lagrange_resource` as `testing/FR-928` prescribes, with a laws suite over a guarded resource
- **WHEN** the product's tests run and its release is built
- **THEN** the derived race runs, the file is classified as a laws suite, and the release holds no kit module
