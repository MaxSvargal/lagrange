## ADDED Requirements

### Requirement: `deployment/FR-12271` - the seat queue is read by one command from any account

`lagrange-lane-gate REPO queue [--json]` SHALL list each held seat of REPO and each waiting run in the order of admission, with its gate, class, tree and the seconds since it began, and for a waiting run the refusal of its last look and the resource that refused: `seats`, `memory`, `load`, `pressure`, `promise` (the run would fit without the growth still due to admitted runs) or `order` (a run that goes first). A mix gate SHALL be shown by its task without its arguments. An account with no settings for REPO SHALL read the values it needs from the owner's file without running it and without sudo. The command SHALL take no seat, write nothing and remove nothing.

#### Scenario: a held seat and two waiting runs {#deployment/FR-12271/S1}
- **GIVEN** the one seat is held, and an attached and a detached run wait
- **WHEN** `queue` runs, and `queue --json`
- **THEN** both name the holder with its gate and tree, and each waiting run with its place, its age and that every seat is busy

#### Scenario: the resource of each refusal {#deployment/FR-12271/S2}
- **GIVEN** runs refused for memory, load, pressure, a promise to admitted runs and a landing that goes first
- **WHEN** `queue --json` runs
- **THEN** each row names its own resource and the text of its refusal

#### Scenario: an account with no settings {#deployment/FR-12271/S3}
- **GIVEN** an account without settings for REPO, an owner's settings it can read, and queue entries of runs that are gone
- **WHEN** it runs `queue --json`
- **THEN** it gets the holders, no command of the settings file has run, and every file of the queue is as before
- **AND** with no settings to read the command exits 2 and says the host has no seats of REPO
