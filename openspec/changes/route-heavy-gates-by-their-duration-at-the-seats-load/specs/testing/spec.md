## ADDED Requirements

### Requirement: `testing/FR-1500` - a seat's duration for a kind is read at the seat's current load

`Gatehouse.HeavyRun.Seat` SHALL report a kind's duration as the median of
the last five green runs of that kind whose recorded load (`load_max` over
the seat's CPUs) lies in the same band as the seat's five-minute load over
its CPUs now; the bands SHALL be under 0.5, 0.5 to under 1, 1 to under 1.5,
and 1.5 and over. With fewer than three such runs it SHALL report the median
of the kind's last five green runs times the ratio of the load factor now to
the median load factor of those runs, the factor being the load over the
CPUs and at least 1 (`testing/FR-1361`). The report SHALL carry the band,
the sample count and `scaled` when it scaled. The route
(`testing/FR-1347`) SHALL use that figure, and its line SHALL name, for each
seat, the seconds, the band and the sample count. `heavy: [load_bands:
false]` SHALL keep today's median.

#### Scenario: a seat busy now is not promised its quiet time {#testing/FR-1500/S1}
- **GIVEN** a remote seat of 32 CPUs whose last five green `mix prepush` rows took 600 s at load 8, three rows at load 48 took 4000 s, and its load now is 45
- **WHEN** the route decides for a `mix prepush` with the local seat reporting 700 s at its own load
- **THEN** the remote seat's figure is 4000 s in band `1.5 and over` with 3 samples, and the run goes to the local seat

#### Scenario: too few runs in the band are scaled {#testing/FR-1500/S2}
- **GIVEN** a seat of 16 CPUs with five green rows of 500 s at load 8 and none above, and its load now is 32
- **WHEN** it reports its duration for that kind
- **THEN** the figure is 1000 s, marked `scaled`, with 5 samples

#### Scenario: the switch keeps the plain median {#testing/FR-1500/S3}
- **GIVEN** the seat of S1 and `heavy: [load_bands: false]`
- **WHEN** it reports its duration
- **THEN** the figure is the median of the last five green rows, as today

### Requirement: `testing/FR-1501` - a seat admits no third heavy run while its lanes are slowed past a bound

Each heavy run's row in the seat history SHALL record the median of its
test lane times (the `lane NAME: ... N s` lines of the run) and the number of
heavy runs the seat held when it was admitted. The queue SHALL NOT admit a
heavy run that would be the third or a later run held at once on the seat
while the median lane time of the seat's last five green rows admitted at
that count or above is over `heavy: [lane_slowdown_max:]` (default 3) times
the median lane time of its last five green rows admitted alone. The ticket
SHALL wait with the text `lanes at N runs take A s, over M times the alone B
s`, and SHALL be admitted when a held run ends. With no row admitted alone,
or `lane_slowdown_max: 0`, admission SHALL be as today.

#### Scenario: a slowed seat keeps the third run back {#testing/FR-1501/S1}
- **GIVEN** a seat with 3 heavy seats, two held, whose rows admitted alone have a median lane time of 300 s and whose rows admitted at 3 runs have a median lane time of 1100 s
- **WHEN** a third heavy run is the queue's head under the load ceiling
- **THEN** it waits with `lanes at 3 runs take 1100 s, over 3 times the alone 300 s`, and is admitted when one held run ends

#### Scenario: a seat within the bound admits as today {#testing/FR-1501/S2}
- **GIVEN** the seat of S1 whose rows admitted at 3 runs have a median lane time of 800 s
- **WHEN** the third heavy run is the head
- **THEN** it is admitted at once

#### Scenario: the second run is never held by the bound {#testing/FR-1501/S3}
- **GIVEN** the seat of S1 with one run held
- **WHEN** a second heavy run is the head
- **THEN** it is admitted at once
