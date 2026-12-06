## ADDED Requirements

### Requirement: `testing/FR-2050` - a portable scan entry stays until no run has read it for a week

`Gatehouse.SourceCache` SHALL keep the portable scans of a repository in the directory beside its pass store named
`source_cache` (`Gatehouse.Tests.Store.beside/2`), so every checkout that shares the pass store shares them. A save of
a portable scan SHALL keep every entry the shared file held and add the entries this run computed, and SHALL drop only
entries no run has read for seven days. A save SHALL NOT remove another scan owner's file of the same module and name
while that file holds an entry read within seven days. Under `GATEHOUSE_ALL` no cached entry SHALL be read.
`lagrange-pass-links` SHALL link a clone's `source_cache` directory to the shared one with the other stores.

#### Scenario: two trees keep each other's entries {#testing/FR-2050/S1}
- **GIVEN** two worktrees of one repository, tree A with file `a.ex` and tree B with file `b.ex` in place of it
- **WHEN** a portable scan runs on A, then on B, then on A again
- **THEN** the third run computes no entry, and the shared file holds the entries of both `a.ex` and `b.ex`

#### Scenario: an entry unread for a week goes {#testing/FR-2050/S2}
- **GIVEN** a shared file whose entry for one blob was last read eight days ago and another read today
- **WHEN** a run saves the scan
- **THEN** the first entry is gone and the second stays

#### Scenario: two clones sharing a pass store share the scans {#testing/FR-2050/S3}
- **GIVEN** two clones of one repository with one `GATEHOUSE_PASS_STORE`
- **WHEN** a portable scan runs in the first clone and then on the same files in the second
- **THEN** the second computes no entry

### Requirement: `testing/FR-2051` - `text` and `package_surface` scan only the files no tree has scanned

`Gatehouse.Text` SHALL read the Cyrillic lines of each text file through a portable scan keyed by the file's blob, and
SHALL apply the `text: [allow:]` entries and their unused-entry findings over the scans of all listed files.
`Gatehouse.PackageSurface` SHALL fetch each file's facts as a portable scan. The findings of either step SHALL equal
those of a run with no cache.

#### Scenario: one changed file is one scan {#testing/FR-2051/S1}
- **GIVEN** a warm shared cache for tree A and tree B that changes one text file of A
- **WHEN** `text` and `package_surface` run on B
- **THEN** each computes the scan of the changed file only, and their findings equal those of a run on B with an empty
  cache

#### Scenario: an allow entry is judged over all files {#testing/FR-2051/S2}
- **GIVEN** a warm shared cache and a tree that deletes the only file an `allow` entry covers
- **WHEN** `text` runs
- **THEN** it reports the entry as covering no file holding Cyrillic, as a run with no cache does

### Requirement: `testing/FR-2052` - a step row says how many scans it reused

A gate step that fetched scans from `Gatehouse.SourceCache` SHALL print `scans R/N reused` in its row of the step
table, R the entries served from a cache and N all entries it fetched, and its `gate_step` event SHALL carry
`scans_reused` and `scans_total`. A step that fetched no scan SHALL print neither.

#### Scenario: the row counts the reuse {#testing/FR-2052/S1}
- **GIVEN** a step that fetches 10 portable scans, 7 of them cached
- **WHEN** the gate runs it
- **THEN** its row reads `scans 7/10 reused` and its `gate_step` event has `scans_reused` 7 and `scans_total` 10
