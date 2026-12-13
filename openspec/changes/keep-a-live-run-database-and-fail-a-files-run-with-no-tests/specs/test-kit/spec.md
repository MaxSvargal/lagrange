## ADDED Requirements

### Requirement: `testing/FR-9173` - a run database is dropped only when its run is gone by the server's own account

A run SHALL hold a session advisory lock on `hashtext` of its database's run
key, `lagrange_test_<pid>_<suffix>`, on its server connection from before its
`CREATE DATABASE` to its end. A later run SHALL drop a run database whose pid
reads as gone (`testing/FR-020`) only after it takes that lock itself and
finds no backend connected to that database in `pg_stat_activity`, and SHALL
release the lock after. A pid that reads as gone from another account or PID
namespace SHALL NOT by itself drop a database.

#### Scenario: a live run another namespace hides keeps its databases {#testing/FR-9173/S1}
- **GIVEN** run databases whose pids all read as gone: one whose run lock is held, one with a connected backend, and three with neither
- **WHEN** a run reaps the shared server
- **THEN** only the three are dropped, the held one's lock is not taken, and each lock it took is released

#### Scenario: a run whose pid is alive here is not touched {#testing/FR-9173/S2}
- **GIVEN** run databases whose pids are alive
- **WHEN** a run reaps the shared server
- **THEN** it sends no statement for them
