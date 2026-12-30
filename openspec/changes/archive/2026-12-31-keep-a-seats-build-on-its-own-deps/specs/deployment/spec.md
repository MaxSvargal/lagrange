## ADDED Requirements

### Requirement: `deployment/FR-12276` - a seat's build reads the seat's own deps

Before `lagrange-lane-gate` starts a run, it SHALL lead each `priv`, `include` and `src` link of the seat's build that
leads to the same directory of the same dep outside the seat to that directory under the seat's own `deps`, when the
seat holds it, whether or not the old target still exists. It SHALL print how many links it moved, and nothing when it
moved none. A link that leads elsewhere SHALL stay as it is.

#### Scenario: a link into a removed deps cache {#deployment/FR-12276/S1}
- **GIVEN** a seat whose build links `html/priv` into a deps cache that was removed, `live/include` into one that stands, and `local/priv` to a directory that is no dep
- **WHEN** a run starts on the seat, and then a second one
- **THEN** both dep links lead to the seat's own `deps`, `local/priv` is unchanged, the first run says it moved 2 links and the second says nothing
