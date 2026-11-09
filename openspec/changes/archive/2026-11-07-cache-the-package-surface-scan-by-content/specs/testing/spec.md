## ADDED Requirements

### Requirement: `testing/FR-1052` - the package surface step reuses what an unchanged file told it

`package_surface` SHALL derive each file's facts in one parse and one
walk, keep them in the gate's content-keyed source cache, and read them
back for a file whose content and scanning module are unchanged. Its
findings SHALL be the findings it reports without the cache.

#### Scenario: a second run parses nothing {#testing/FR-1052/S1}
- **GIVEN** a fixture repository of two packages, one naming the other's export, after one `package_surface` run
- **WHEN** the step runs again with no file changed
- **THEN** no file is parsed and the findings equal the first run's

#### Scenario: an edited file is read again {#testing/FR-1052/S2}
- **GIVEN** the fixture of S1 after one run
- **WHEN** the consumer file stops naming the export and the step runs again
- **THEN** only that file is parsed and the export is reported unused
