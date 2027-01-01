## ADDED Requirements

### Requirement: `deployment/FR-12315` - a lane run that fits beside a waiting landing starts

A landing that waits for memory SHALL keep its place and the memory it needs, and a lane run that fits beside that need
SHALL start. Where `coding-loop/FR-2229`, `deployment/FR-12302` or `deployment/FR-12308` would refuse a lane claim for
waiting landings, the claim SHALL go on to the other rules of admission while all of these hold:

- every such landing was last refused for the memory of `lagrange-runs.slice` or for `MemAvailable`;
- the expected memory of the claim and of those landings together is at most the free memory of the slice and of the
  host, less the reserve and the growth still due, and where the landings alone exceed that, with what the runs
  admitted before the oldest of those waits are counted at;
- the oldest of those waits is younger than the 95th percentile of the wall time of the last 40 runs of
  `LANE_GATE_LOGS/runs.tsv`; with fewer than ten such runs no claim goes on.

A free seat SHALL stay for each waiting landing of the claim's repository. The reserve, the pressure bounds, the cost
and the number of seats SHALL stay as they are.

#### Scenario: a small run starts, a larger one yields {#deployment/FR-12315/S1}
- **GIVEN** a landing of `demo` counted at 20000 MB that waits for memory, 20000 MB left, and an earlier run counted at 10000 MB
- **WHEN** lane claims counted at 2000 MB and at 6000 MB arrive, of `demo` and of `other`
- **THEN** the small ones are admitted; the larger ones exit 75 with the line of `coding-loop/FR-2229` and of `deployment/FR-12302`

#### Scenario: small runs never add up to the landing's memory {#deployment/FR-12315/S2}
- **GIVEN** the landing of S1 and lane runs of 2000 MB each admitted since it came
- **WHEN** one more claim of 2000 MB arrives
- **THEN** it is admitted beside one such run and refused beside two

#### Scenario: the landing's wait is bounded by a measured time {#deployment/FR-12315/S3}
- **GIVEN** recorded runs of 600 s each
- **WHEN** a small claim arrives after the landing waited 500 s, then 600 s, and then with six recorded runs
- **THEN** only the first is admitted

#### Scenario: a free seat stays for the landing {#deployment/FR-12315/S4}
- **GIVEN** three seats, one and then two of them held
- **WHEN** a small claim arrives
- **THEN** it is admitted with two seats free and refused with one

#### Scenario: a wait for anything else holds every lane run {#deployment/FR-12315/S5}
- **GIVEN** a landing that waits for the CPU pressure, for a seat, or with no refusal written yet
- **WHEN** a small claim arrives
- **THEN** it exits 75 with `a landing check waits for the next free seat and goes first`

#### Scenario: a real landing and a real small check {#deployment/FR-12315/S6}
- **GIVEN** `precommit --class=land --wait` that waits for memory, with a ticket and without one
- **WHEN** a small check arrives, and the memory comes free after it
- **THEN** the small check ends with exit 0 while the landing waits, and then the landing runs

## MODIFIED Requirements

### Requirement: `deployment/FR-12302` - a landing waits for the host before every lane check

The mix of a loop host (`deployment/FR-1676`) SHALL ask the first check host again with `--wait` for a run of class
`land` that no check host took, so the landing waits there as `coding-loop/FR-2229` says instead of asking anew. While
an attached landing waits for the host, every lane claim of any other repository of the account, but for one that `deployment/FR-12315` lets start, SHALL be refused with
`a landing of REPO waits for the host and goes first`, for at most `LANE_GATE_LAND_HOLD_S` seconds (default 1800) from
the start of that wait. A run that holds a seat SHALL go on.

#### Scenario: a lane of another repository lets the landing in {#deployment/FR-12302/S1}
- **GIVEN** a landing of `demo` that waits for the memory of the host
- **WHEN** a lane claim of `other`, the same account's, arrives
- **THEN** it exits 75 with `a landing of demo waits for the host and goes first`, and once the landing has ended a lane claim of `other` runs

#### Scenario: the hold ends {#deployment/FR-12302/S2}
- **GIVEN** the landing of S1 with `LANE_GATE_LAND_HOLD_S=0`
- **WHEN** a lane claim of `other` arrives
- **THEN** it runs

#### Scenario: a landing command asks to wait {#deployment/FR-12302/S3}
- **GIVEN** a loop host whose check host refuses the first claim
- **WHEN** `mix test` runs with `LAGRANGE_MIX_CLASS=land`, then with no class
- **THEN** the landing's second claim carries `--wait`, and no claim of the lane's does

### Requirement: `deployment/FR-12307` - a run cut before its end counts at the fallback of its gate at least

A run whose unit the host ended for memory SHALL hold `Finished with result: oom-kill` in its log and 1 in the OOM column
of its row, so that `stats` (`deployment/FR-9335`) counts it. Such a run, and one whose own cost counts a process the
kernel ended for memory while the run itself failed, SHALL exit 75, which is no verdict, with the log line `lane-gate:
seat N of REPO ended for memory, peak P MB, limit L MB of lagrange-runs.slice; no verdict, run it again`, or `limit the
memory of the host` where the slice has none to read. It SHALL name no red step, and its seat SHALL not be suspect for
it. A run that passed and one that the entry stopped SHALL keep their exit.

Where `deployment/FR-12301` reads the rows of `LANE_GATE_LOGS/runs.tsv`, a row whose OOM column holds `-`, which is a run that ended before its unit read its own cost, or a number over 0 SHALL count at its recorded memory or at the fallback of `deployment/FR-1586` for its gate, whichever is larger. A row of a run that ended by itself, and a row without that column, SHALL count as before.

#### Scenario: cut runs do not lower the expected memory {#deployment/FR-12307/S1}
- **GIVEN** `MemAvailable` of 9000 MB and five recorded `precommit` runs with 3300 MB anonymous and `-` or 1 in the OOM column
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it exits 75 with `under the peak 6144 MB`; with 7000 MB in those rows it says `under the peak 7000 MB`

#### Scenario: a run that ended by itself counts as recorded {#deployment/FR-12307/S2}
- **GIVEN** the same memory and rows with 0 in the OOM column
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it is admitted

#### Scenario: a run the host ended for memory is no red {#deployment/FR-12307/S3}
- **GIVEN** a `precommit` whose unit ends with the result `oom-kill`, and one whose unit ends with `timeout`, both with exit 1 and no cost of their own
- **WHEN** they end
- **THEN** the first exits 75, its log names the result, the limit and `no verdict, run it again` and no red step, and its row holds 1 in the OOM column; the second exits 1 and its row holds `-`; `stats` says `1 OOM-killed`

### Requirement: `deployment/FR-12308` - a landing starts on the first check host with room

Where a loop host names more than one check host, a run of class `land` that none took SHALL ask each of them again at
every poll, the primary first, and never with `--wait`, in place of what `deployment/FR-12302` says of the first host.
The lane gate SHALL answer an attached landing that carries a ticket (`deployment/FR-12262`) and no `--wait` at once,
with exit 75 and its place, whether seats or the host refuse it. While such a ticket is renewed within
`LANE_GATE_TICKET_S`, it SHALL hold back the lane claims of its repository, and those of the account's other
repositories where the host refused it, as an attached landing that waits there does (`coding-loop/FR-2229`,
`deployment/FR-12302`) and with the exception of `deployment/FR-12315`, the latter for at most `LANE_GATE_LAND_HOLD_S` from the ticket's arrival. The time a claim
waits inside a check host SHALL count to `LAGRANGE_MIX_MAX_WAIT_S`, and a run with no check host SHALL wait for room
within the same bound.

#### Scenario: the first host has no free seat {#deployment/FR-12308/S1}
- **GIVEN** a landing whose first check host keeps its one seat busy, and a second host refusing for its load
- **WHEN** the load of the second host falls
- **THEN** the landing runs there while the first host's seat is still held; until then a lane claim on either host exits 75 with `a landing check waits for the next free seat and goes first`, and after it the landing's place on the first host is gone

#### Scenario: the first host is busy {#deployment/FR-12308/S2}
- **GIVEN** the landing of S1 with a free seat on the first host, whose load refuses it for good
- **WHEN** the load of the second host falls
- **THEN** the landing runs there, and the lane claims yield as in S1

#### Scenario: the hold on another repository is bounded {#deployment/FR-12308/S3}
- **GIVEN** a ticket of a landing of `demo` whose last refusal ends with `the host is busy`
- **WHEN** a lane claim of `other`, the same account's, arrives
- **THEN** it exits 75 with `a landing of demo waits for the host and goes first`; with a ticket not renewed for longer than `LANE_GATE_TICKET_S`, or one older than `LANE_GATE_LAND_HOLD_S`, it is not refused for that landing

#### Scenario: no check host and no room {#deployment/FR-12308/S4}
- **GIVEN** a loop host with no check host whose CPU is at its ceiling, and `LAGRANGE_MIX_MAX_WAIT_S=1`
- **WHEN** `mix test` runs
- **THEN** it says that it waits for room, and exits 75 with `waited N s for room here; stopped`
