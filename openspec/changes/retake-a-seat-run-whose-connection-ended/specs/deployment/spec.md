## ADDED Requirements

### Requirement: `deployment/FR-12312` - a seat run whose connection ended gives its verdict or none

The mix of a loop host (`deployment/FR-1676`) SHALL send each run over an ssh connection of its own (`ControlPath=none`)
with `ServerAliveInterval=15` and `ServerAliveCountMax=4`. When a seat took the run and ssh then ends with 255 and no
whole result, the mix SHALL ask the same host for the run with `--rejoin` and the run's ticket, again at every poll
while the host does not answer, for at most `LAGRANGE_MIX_REJOIN_S` (300) seconds, and SHALL use the output, the result
and the exit it gets as the run's. The lane gate SHALL answer `--rejoin` by joining the live run of that ticket, tree
and command, else with the result it kept, else with exit 75, and SHALL start nothing. It SHALL keep the result, the log
and the exit of a mix run with a ticket for at least ten minutes. When the host has no such run or does not answer, the
mix SHALL start the run again, once, from the tree it sent, on the first host that takes it; after a second loss it
SHALL say `no verdict` and exit 75, never 255. It SHALL apply one result at most.

#### Scenario: the run still goes on {#deployment/FR-12312/S1}
- **GIVEN** a command that takes a while on a seat and changes a file
- **WHEN** the connection ends after the seat's first line, also when the host does not answer the first question for the run
- **THEN** the mix joins the run, exits with its code and has the changed file here, and the command ran once

#### Scenario: the run ended meanwhile {#deployment/FR-12312/S2}
- **GIVEN** the command of S1
- **WHEN** the connection ends before the result came and the run ends on its seat
- **THEN** the mix gets the result the host kept, with its log and exit, and the command ran once

#### Scenario: the run is gone {#deployment/FR-12312/S3}
- **GIVEN** a run whose seat is gone with its connection
- **WHEN** the host answers that it has no such run, or does not answer within the bound
- **THEN** the mix says that the run starts again, once, and gives the verdict of that run

#### Scenario: the run is lost twice {#deployment/FR-12312/S4}
- **GIVEN** a run started again after a loss
- **WHEN** it is lost too
- **THEN** the mix says `no verdict`, exits 75 and changes nothing here

#### Scenario: the connection is the run's own {#deployment/FR-12312/S5}
- **WHEN** a command goes to a seat
- **THEN** its ssh names `ControlPath=none`, `ServerAliveInterval=15` and `ServerAliveCountMax=4`
