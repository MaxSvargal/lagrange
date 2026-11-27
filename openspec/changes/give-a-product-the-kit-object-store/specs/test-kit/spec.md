## ADDED Requirements

### Requirement: `testing/FR-1581` - a suite that starts ExUnit itself gets the kit's object store

The test kit SHALL offer, on its public surface (`testing/FR-055`), one function that gives a suite
which does not start through `LagrangeTestKit.start/1` the kit's object store as OS-style variables:
`LAGRANGE_OBJECTS_ENDPOINT`, `LAGRANGE_OBJECTS_REGION`, `LAGRANGE_OBJECTS_ACCESS_KEY_ID`,
`LAGRANGE_OBJECTS_SECRET_ACCESS_KEY` and `LAGRANGE_OBJECTS_BUCKET`, plus any other
`LAGRANGE_OBJECTS_*` variable the store's environment holds. The store SHALL be found as
`testing/FR-086` finds it: the one the given environment names, else the development store, else
the kit's own container, so a host needs no store variables of its own. The bucket SHALL be one
of the run's own, made as `testing/FR-086` makes it, and SHALL be emptied and removed after the
suite. When no bucket of its own can be made, the variables SHALL name the shared bucket, the
function SHALL say why once, and it SHALL NOT raise.

#### Scenario: a suite gets the store and a bucket of its own {#testing/FR-1581/S1}
- **GIVEN** a host where the kit's store answers (the development store or the kit's container)
- **WHEN** a suite calls the function with its OS environment
- **THEN** the variables name a bucket named for the run's OS process, and an object written there through them reads back

#### Scenario: the named store is kept and the run's bucket goes after the suite {#testing/FR-1581/S2}
- **GIVEN** an environment naming a store, its admin API and its key
- **WHEN** the variables are made and the suite ends
- **THEN** they hold that endpoint and key, the default region and the run's bucket, and the bucket no longer exists after the suite

#### Scenario: no admin API {#testing/FR-1581/S3}
- **GIVEN** an admin endpoint that refuses connections
- **WHEN** the variables are made
- **THEN** they name the shared bucket, one line says why, and nothing is to be removed after the suite
