## ADDED Requirements

### Requirement: `verification/FR-1181` - the source cache is read only by the tree that wrote it

The source cache SHALL name each scan file by the scan and the project
root, so a run SHALL read only scan files written under its own root, and
a scan file under another root SHALL be removed when the same scan is
saved, as `verification/FR-902` removes one under another module hash.

#### Scenario: a scan file cloned from another tree is not read and ends gone {#verification/FR-1181/S1}
- **GIVEN** a scan file under the name a tree without the root hash would use, holding a row for an existing file
- **WHEN** a run fetches that file and saves the scan
- **THEN** the fetch scans the file instead of returning the cloned row, and the cloned scan file no longer exists
