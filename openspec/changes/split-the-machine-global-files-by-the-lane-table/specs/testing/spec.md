## ADDED Requirements

### Requirement: `testing/FR-1508` - the lane table bounds the machine-global items

A test step SHALL cut each rank's machine-global files of the serial lane by recorded duration into at most the table's `machine_global_partitions/0` items, or at most two items when the table exports no such function, and SHALL run at most that many machine-global items at once, the longest first. Each item SHALL keep its own name in the prediction record, so a prediction miss names it.

#### Scenario: a table of four cuts a rank into four items {#testing/FR-1508/S1}
- **GIVEN** a table whose `machine_global_partitions/0` returns 4 and one rank of machine-global files recorded at 700, 700, 700, 700, 100 and 80 s
- **WHEN** the step's items are built
- **THEN** the rank has four machine-global items and none is predicted above 800 s

#### Scenario: no more items run at once than the table holds {#testing/FR-1508/S2}
- **GIVEN** a table returning 2 and machine-global items in three ranks
- **WHEN** the step runs
- **THEN** at no tick do more than two machine-global items run, and a waiting machine-global item starts when one ends

#### Scenario: a table that exports nothing keeps two {#testing/FR-1508/S3}
- **GIVEN** a table without `machine_global_partitions/0` and one rank of six machine-global files
- **WHEN** the step's items are built
- **THEN** the rank has at most two machine-global items
