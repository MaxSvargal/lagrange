## ADDED Requirements

### Requirement: `coding-loop/FR-2037` - one read-only command answers an orchestrator check-in

`mix lagrange.loop checkin [--since TIME] [--json]` SHALL print the host's one-minute load per CPU; each loop that ended after the stored cursor (or `--since`), with its change and exit code, read from the loop store; each held slot and heavy seat with its holder pid and whether that pid is alive; for each loop repository whose mirror holds `green`, the `main` and `green` shas, green's committer age and the number of commits `main` is ahead; and each live run with no event in the last 30 minutes with the time of its last event. It SHALL then store the time of this check-in as the cursor in the person's state directory. It SHALL start, stop, free and move nothing. `--json` SHALL carry the same sections as keys.

#### Scenario: only what is new since the last check-in {#coding-loop/FR-2037/S1}
- **GIVEN** fixture loops that ended with exit 75 before the stored cursor and with exit 10 after it
- **WHEN** `checkin --json` runs
- **THEN** the ended section holds only the exit 10 loop, and a second `checkin --json` holds none

#### Scenario: a dead holder is named {#coding-loop/FR-2037/S2}
- **GIVEN** a held fixture slot whose recorded pid is not alive and a held seat whose pid is alive
- **WHEN** `checkin --json` runs
- **THEN** the holders section names both pids, the slot's as dead and the seat's as alive, and both locks are still present afterwards

#### Scenario: green and stalled runs {#coding-loop/FR-2037/S3}
- **GIVEN** a bare fixture mirror whose green is 40 commits behind main, and a live fixture run whose last event is 45 minutes old
- **WHEN** `checkin --json` runs
- **THEN** it reports green 40 commits behind with its age, and the stalled section names that run with the time of its last event
