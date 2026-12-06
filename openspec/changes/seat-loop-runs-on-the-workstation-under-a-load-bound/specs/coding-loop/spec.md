## ADDED Requirements

### Requirement: `coding-loop/FR-2034` - a workstation declared a seat takes loop runs while its load is under its bound

`hosts add local --seat` SHALL record the workstation as a loop seat in the person's hosts file with its loop root, a bound `max_load_per_core` (default 1.0) and a run cap (default 3). `mix lagrange.loop run CHANGE --host auto` SHALL start the run on the loop host when its admission admits it, and otherwise on the workstation seat when the seat's one-minute load divided by its cores is under its bound and it holds fewer live runs than its cap, recording a `lane` ledger entry that names the reason and both load figures. When neither admits it, the command SHALL start nothing and print both refusals. The bound SHALL never stop a running run. `hosts --json` SHALL list the seat with its load per core, its bound, its cap and its live runs.

#### Scenario: a full host and a light workstation {#coding-loop/FR-2034/S1}
- **GIVEN** a fixture loop host whose admission refuses, and a seat at load 0.3 per core under a bound of 1.0 holding one run of three
- **WHEN** `run CHANGE --host auto` runs
- **THEN** the run starts on the seat and a `lane` entry names the host's refusal and both load figures

#### Scenario: a loaded workstation takes no new run {#coding-loop/FR-2034/S2}
- **GIVEN** a fixture loop host whose admission refuses, and a seat at load 1.5 per core under a bound of 1.0
- **WHEN** `run CHANGE --host auto` runs
- **THEN** no run starts, the command prints both refusals, and the seat's running runs keep running

#### Scenario: the seat is listed {#coding-loop/FR-2034/S3}
- **GIVEN** a recorded seat holding two runs
- **WHEN** `hosts --json` runs
- **THEN** the seat's row holds its load per core, its bound, its cap and both runs
