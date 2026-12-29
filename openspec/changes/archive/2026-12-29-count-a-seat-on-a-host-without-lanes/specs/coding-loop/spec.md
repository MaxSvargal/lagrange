## ADDED Requirements

### Requirement: `coding-loop/FR-2257` - a host with no `lanes` counts its seat at the watch's run limit

When neither the host profile (`coding-loop/FR-140`) nor the product's `loop:` settings set `lanes`, the seat's lanes
(`coding-loop/FR-561`) SHALL be the run limit the watch obeys at that tick, and its `lanes_min` SHALL equal it, so the
watch records the seat's tick and the figures of `coding-loop/FR-562`, the refill of `coding-loop/FR-563` and the items
of `coding-loop/FR-564` and `coding-loop/FR-2132` hold on every host. Each tick record SHALL name where its lanes came
from: `profile`, `loop` or `limit`. A profile or `loop:` value for `lanes` SHALL keep its meaning and its place.

#### Scenario: no lanes anywhere records the tick at the limit {#coding-loop/FR-2257/S1}
- **GIVEN** no host profile `lanes`, no `loop: [lanes:]`, a run limit of 6 and 4 running loops
- **WHEN** the watch ticks
- **THEN** it records one seat tick with lanes 6, target 6, running 4, 2 idle slots under one cause, and lanes from `limit`

#### Scenario: a profile value keeps its place {#coding-loop/FR-2257/S2}
- **GIVEN** a host profile with `lanes: 3` and a run limit of 6
- **WHEN** the watch ticks
- **THEN** the tick record holds lanes 3 from `profile`, and no fourth loop starts
