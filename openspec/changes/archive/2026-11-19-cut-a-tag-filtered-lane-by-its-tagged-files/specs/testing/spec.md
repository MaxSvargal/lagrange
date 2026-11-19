## ADDED Requirements

### Requirement: `testing/FR-1380` - a tag-filtered lane is cut by its tagged files and never red for running none

A base lane whose args filter with `--only TAG` SHALL take into a step's
items only the selected files that can hold a test tagged TAG, read from
the source without running: a file that names TAG, or whose closure holds a
file other than a test helper that sets a tag and names TAG. It SHALL NOT
leave out a file whose tests carry TAG through a case template. A lane left
with no file SHALL be dropped. An item that names test files, filters with
`--only`, and whose `mix test` selected no test of them SHALL pass with zero
tests; an item with a failed test SHALL fail.

#### Scenario: the cut takes the tagged files {#testing/FR-1380/S1}
- **GIVEN** a `--only storage` lane and seven selected files, one with a test tagged `:storage`, one whose case template tags its module `storage: true`, and five with no tagged test, each predicted at 60 s on a cap of 4
- **WHEN** the queue is built
- **THEN** the lane's items hold exactly the two tagged files, and a selection of only the five untagged files makes no item of that lane

#### Scenario: an item whose filter selects no test {#testing/FR-1380/S2}
- **GIVEN** two `--only storage` items, one of a file that names `storage:` in a map and holds no tagged test, the other of a file with a passing tagged test
- **WHEN** the items run
- **THEN** the run is green, and the same items with the tagged test failing are red
