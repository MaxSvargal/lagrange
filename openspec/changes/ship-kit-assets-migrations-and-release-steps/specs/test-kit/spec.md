## ADDED Requirements

### Requirement: `testing/FR-1463` - a prod config test takes the framework's required variables from one call

`Lagrange.Product.Names.example_env(product, env)` SHALL return a map
from each variable that a registered row of `product` requires in `env`
with no default, to an example value. The value SHALL be the row's
`example:` when it declares one, else a fixed placeholder. A row whose
value must parse or must have a size SHALL declare `example:`. Names
SHALL read `example:` as a row key and SHALL NOT pass it to the option
schema. A product's prod config test SHALL get the framework's variables
by passing this map to `LagrangeTestKit.Env.with_env/1`, and SHALL list
only its own variables by hand.

#### Scenario: every framework row is satisfied {#testing/FR-1463/S1}
- **GIVEN** a fixture product that registers `Lagrange.Hosting.Extension` and every extension in `lagrange_hosting`'s dependencies
- **WHEN** a test calls `with_env(Lagrange.Product.Names.example_env(product, :prod))` and then `Lagrange.Product.Runtime.config(product, :prod)`
- **THEN** it returns with no raise

#### Scenario: a new required row arrives in the map {#testing/FR-1463/S2}
- **GIVEN** the fixture product with one more row `required_in: [:prod]` and `example: "x"`
- **WHEN** `example_env(product, :prod)` runs
- **THEN** the map holds that row's variable with `"x"`, and a test written before the row still passes S1

#### Scenario: a row the product does not register is absent {#testing/FR-1463/S3}
- **GIVEN** a fixture product that does not register hosting
- **WHEN** `example_env(product, :prod)` runs
- **THEN** the map holds no `SANDBOX_CREDENTIAL_KEY`
