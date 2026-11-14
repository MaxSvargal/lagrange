## ADDED Requirements

### Requirement: `deployment/FR-378` - a loop host's converge refuses an inventory over its memory, cores, connections or ports

Before any change, a loop host's converge SHALL count the demand on
memory, cores, PostgreSQL connections and ports of the inventory's loop
turns, process pools, heavy seats, serve rows and cluster, and SHALL
refuse when any demand exceeds the machine's or the cluster's supply. The
connection demand SHALL be the figure of `deployment/FR-376`. The refusal
SHALL name each resource over budget, every term with its figure and the
variable behind it. A converge that fits SHALL write each resource's
supply and a heavy run's need where the heavy-run queue reads them.

#### Scenario: a fixture host that fits, and one seat too many {#deployment/FR-378/S1}
- **GIVEN** a 64 GiB, 16-core host with a 4 GiB reserve, three heavy seats of 14 GiB and 4 cores, 32 turns of 300 MB, one serve row of 1 GiB, `shared_buffers` 4 GiB and 141 connections of 400
- **WHEN** the declaration loads, and again with four heavy seats
- **THEN** the first loads and writes the budget file, and the second is refused on memory alone, naming 71.8 GiB over 60 GiB, the 4 seats and `lagrange_heavy_run_memory`

#### Scenario: cores and ports {#deployment/FR-378/S2}
- **GIVEN** the fixture host with five heavy seats of 8 GiB and 4 cores, and then three seats of S1 whose port blocks overlap a serve row's port
- **WHEN** each declaration loads
- **THEN** the first is refused on cores alone naming 20 over 16, and the second on ports alone naming the port, the seat and the serve row

#### Scenario: the connection row is the loop database budget's {#deployment/FR-378/S3}
- **GIVEN** rows whose `deployment/FR-376` budget is 397 on a cluster of 400 with reserve 20
- **WHEN** the declaration loads
- **THEN** it is refused once, on connections, naming 397 over 380, and the memory, cores and ports rows are printed with their figures
