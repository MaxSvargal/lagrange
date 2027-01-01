## MODIFIED Requirements

### Requirement: `coding-loop/FR-2229` - a landing with --wait waits out the host

An attached `lagrange-lane-gate REPO GATE --wait` claim of class `land` or `main` refused for the host, a refusal line
ending `the host is busy` (CPU pressure or free memory of `deployment/FR-1586`, the idle floor, the cost), SHALL wait
as a landing refused for seats waits: it SHALL print `REFUSAL; place P, this landing check waits for the host`, P the
number of landings waiting, every lane claim but one that `deployment/FR-12315` lets start SHALL meanwhile be refused with `a landing check waits for the next free
seat and goes first` (`coding-loop/FR-1970`), and it SHALL take a seat once no refusal holds. While the refusal is for
the host after `LANE_GATE_LOAD_WAIT_S` seconds (default 7200) from the start of its wait, it SHALL exit 75 with
`waited S s for the host; REFUSAL` and start no unit. A claim without `--wait` or of class `lane` SHALL keep the
refusal of `deployment/FR-1586`.

#### Scenario: a train landing waits out the pressure {#coding-loop/FR-2229/S1}
- **GIVEN** a pressure file whose `some avg60` is 20.37 and a bound of 20
- **WHEN** `precommit --class land --urgent --wait` arrives, a lane `precommit` arrives while it waits, and then `some avg60` falls to 12.00
- **THEN** the landing prints `place 1, this landing check waits for the host`, the lane claim exits 75 with `a landing check waits for the next free seat and goes first`, and the landing runs and exits 0

#### Scenario: the wait is bounded {#coding-loop/FR-2229/S2}
- **GIVEN** the host of S1 with `LANE_GATE_LOAD_WAIT_S=2` and a pressure that stays
- **WHEN** the landing arrives
- **THEN** it exits 75 with `waited 2 s for the host; cpu pressure 20.37 at or over the bound 20 (some avg60); the host is busy`, starts nothing and leaves no waiting mark

#### Scenario: without --wait, or as a lane, the refusal stands {#coding-loop/FR-2229/S3}
- **GIVEN** the host of S1
- **WHEN** `precommit --class land --urgent` and `precommit --wait` arrive
- **THEN** each exits 75 at once with the pressure line

### Requirement: `coding-loop/FR-10398` - one classifier gives a log its owner

`Lagrange.Loop.Verdict.classify/1` SHALL give a failed gate or train run one owner, `code`, `harness` or `base_red`, and a cause, from its exit status, log, environment, failing steps, findings, failures and memory-pressure reading, by ordered rules where the first match wins. The gate's parse, the run class, the harness verdict and the train class SHALL take the owner from it. A dependency that could not compile, a stop at the wall time or exit 124, an exit 137 or a VM-ceiling halt, a run whose log holds the memory end of `deployment/FR-12307`, whatever it printed before, and a train red of timeouts over enough shards and files whose memory pressure was not read SHALL be `harness`; a failed run naming no step, finding or failure SHALL be `harness`. No other module of the verdict path SHALL define a `classify` or a `harness?`. A VM-ceiling halt is the harness's because the ceiling is the seat's share (`verification/FR-1179`); `coding-loop/FR-1590` keeping it `real` is retired by SCR-001 of this change.

#### Scenario: stored incident logs have one owner {#coding-loop/FR-10398/S1}
- **GIVEN** the stored logs of the 12-04 hostname red, the 12-05 serial exit 137, the 12-13 dependency compile failure, the 12-19 VM-ceiling halt and a 12-19 wall-time stop
- **WHEN** each is fed to the gate's parse, the run class, the harness verdict, the train class and `Verdict.classify/1`
- **THEN** all five give the hostname red `code` and the others `harness`

#### Scenario: unread memory pressure is the harness's {#coding-loop/FR-10398/S2}
- **GIVEN** a train red of 21 timeouts over 7 files in 4 shards with no pressure reading
- **WHEN** every classifier reads it
- **THEN** each gives `harness`

#### Scenario: one module classifies {#coding-loop/FR-10398/S3}
- **GIVEN** the modules `gate`, `gate_class`, `harness_verdict`, `harness_class` and `verdict`
- **WHEN** their definitions are scanned
- **THEN** only `Lagrange.Loop.Verdict` defines `classify` and `harness?`

#### Scenario: a ceiling halt at the seat's share is harness {#coding-loop/FR-10398/S4}
- **GIVEN** a train halt with status 137 and the ceiling line under pressure 48%
- **WHEN** the queue classes it
- **THEN** the class is `harness` and one rerun is queued

#### Scenario: a run the host ended for memory is run again {#coding-loop/FR-10398/S5}
- **GIVEN** a gate log with a failing test and then the line of `deployment/FR-12307`
- **WHEN** the gate's parse and `Verdict.classify/1` read it
- **THEN** both give `harness`, and no finding is kept
