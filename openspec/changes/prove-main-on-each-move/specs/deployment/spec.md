## ADDED Requirements

### Requirement: `deployment/FR-2221` - a move of main starts its whole proof, debounced

On every host where the role installs `lagrange-green-full`, it SHALL also install and enable `lagrange-green-move.timer`, every `lagrange_loop_green_move_minutes` (default 5), whose service SHALL run `lagrange-green --quiet-for SECONDS` for each prepush row with `lagrange_loop_green_quiet_s` (default 600), and SHALL remove both where it removes `lagrange-green-full`. With `--quiet-for`, `lagrange-green` SHALL prove the mirror's `main` tip only when `lagrange-green-full` does not name it and it has been the tip for at least SECONDS, and SHALL exit 0 without a proof otherwise or while another proof of the repository holds the lock. The nightly timer SHALL stay.

#### Scenario: a quiet tip is proved {#deployment/FR-2221/S1}
- **GIVEN** a mirror whose `main` tip was first seen 15 minutes ago and has no line in `lagrange-green-full`
- **WHEN** `lagrange-green --quiet-for 600` runs
- **THEN** it starts the prepush of that tip

#### Scenario: a tip that just moved waits {#deployment/FR-2221/S2}
- **GIVEN** a mirror whose `main` moved since the last run
- **WHEN** `lagrange-green --quiet-for 600` runs
- **THEN** it records the new tip, starts no prepush and exits 0

#### Scenario: the move timer follows the nightly one {#deployment/FR-2221/S3}
- **GIVEN** an inventory with one host that proves green and one that does not
- **WHEN** the role's tasks are rendered
- **THEN** only the first gets `lagrange-green-move.timer` and its service, with one `ExecStart` per prepush row

### Requirement: `deployment/FR-2222` - a proof a stop ends is no verdict and is proved again a bounded number of times

When `lagrange-green` is stopped while it waits on a prepush, it SHALL cancel that prepush, print `stopped, not a verdict`, write neither the red marker nor `lagrange-green-full`, leave `green`, and exit 75. A prepush that ends with 130, 137 or 143 SHALL be no verdict in the same way. Each such end SHALL count for its tip in the mirror's `lagrange-green-stops`; when a tip's count passes `lagrange_loop_green_stop_retries` (default 3), `lagrange-green` SHALL write `stopped N times` for it to `lagrange-green-full` and SHALL NOT write the red marker. The role SHALL give the proof services a `TimeoutStopSec` that covers the cancel.

#### Scenario: a stop leaves main unjudged {#deployment/FR-2222/S1}
- **GIVEN** `lagrange-green` waiting on a prepush of tip `T`
- **WHEN** it receives `TERM`
- **THEN** the prepush is cancelled, the red marker and `lagrange-green-full` are unchanged, it exits 75, and the next run proves `T`

#### Scenario: a killed prepush is no verdict {#deployment/FR-2222/S2}
- **GIVEN** a prepush helper whose `--wait` exits 143
- **WHEN** `lagrange-green` runs
- **THEN** it writes no `failed` line and exits 75

#### Scenario: repeated stops end in a marked tip, not a red main {#deployment/FR-2222/S3}
- **GIVEN** `lagrange_loop_green_stop_retries` of 3 and a tip stopped three times
- **WHEN** its fourth proof is stopped
- **THEN** `lagrange-green-full` names the tip with `stopped 4 times` and the red marker is absent
