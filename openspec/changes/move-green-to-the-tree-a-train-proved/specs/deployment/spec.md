## ADDED Requirements

### Requirement: `deployment/FR-1950` - a train that lands on a green prepush of its exact tree moves green to the landed commit

After `lagrange-trainq` pushes `main` for a train whose `prepush` was green, it SHALL move the mirror's `refs/heads/green` to the pushed commit when the pushed commit's tree equals the tree the prepush judged and the green it read is an ancestor of the pushed commit, with an `update-ref` that names that old green as its expected value. It SHALL record one `green-move` row in the host's verdict stream naming the repository, the old and new sha, `by=train` and the train. A red gate, a tree mismatch, an old green that is not an ancestor, or a failed `update-ref` SHALL leave green unchanged and log one line naming the train and the reason. The train SHALL never move green backward.

#### Scenario: a landed train moves green {#deployment/FR-1950/S1}
- **GIVEN** a bare fixture mirror whose green is an ancestor of main, and a train whose green prepush judged tree T
- **WHEN** the train pushes main to a commit whose tree is T
- **THEN** green is that commit, and the stream holds one `green-move` row naming the old and new sha, `by=train` and the train

#### Scenario: a pushed tree that differs from the judged one {#deployment/FR-1950/S2}
- **GIVEN** a train whose prepush judged tree T, and a pushed commit whose tree is not T
- **WHEN** the train's main push succeeds
- **THEN** green is unchanged and one line names the train and `tree differs`

#### Scenario: green moved by another writer {#deployment/FR-1950/S3}
- **GIVEN** a train whose prepush was green, and green moved by another writer between the train's read and its update to a commit that is not an ancestor of the pushed commit
- **WHEN** the train's main push succeeds
- **THEN** green keeps the other writer's commit and one line names the train and `green not an ancestor`
