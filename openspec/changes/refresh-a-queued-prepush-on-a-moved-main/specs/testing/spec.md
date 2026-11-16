## ADDED Requirements

### Requirement: `testing/FR-1316` - a prepush whose base moved while it waited refreshes inside its seats

When the local base of a `prepush` is behind its upstream after the fetch of `testing/FR-1234`, and `GATEHOUSE_BASE_REFRESH` names a command, the gate SHALL keep holding the seats it took and run that command in the checkout. When the command exits 0 and the local base is no longer behind, the gate SHALL print `base moved to <short sha>: refreshed`. It SHALL then run the gate again as a child process inside the same seats, taking no further seat, and exit with the child's code. A refresh command that exits non-zero SHALL end the run before its first step, as `testing/FR-1234` refuses, with the command's last output line added. One run SHALL refresh at most twice. A base behind for a third time SHALL be refused as `testing/FR-1234` refuses. Without the variable, `testing/FR-1234` SHALL apply unchanged.

#### Scenario: main moved during the wait {#testing/FR-1316/S1}
- **GIVEN** a fixture checkout whose local `main` is A and whose `origin/main` is B, a descendant of A, a `GATEHOUSE_BASE_REFRESH` command that fast-forwards the local `main` to B, and `GATEHOUSE_HOST_HEAVY_RUNS=1`
- **WHEN** `mix prepush` takes the host seat and starts
- **THEN** the log holds `base moved to <B short>: refreshed`, the base line names B, the steps run, and the host seat records show one holder for the whole run

#### Scenario: the refresh fails {#testing/FR-1316/S2}
- **GIVEN** the checkout of S1 and a refresh command that prints `merge conflicts in mix.lock` and exits 1
- **WHEN** `mix prepush` starts
- **THEN** it refuses before any step, names A, B and `merge conflicts in mix.lock`, and exits non-zero

#### Scenario: no refresh command {#testing/FR-1316/S3}
- **GIVEN** the checkout of S1 and no `GATEHOUSE_BASE_REFRESH`
- **WHEN** `mix prepush` starts
- **THEN** it refuses before any step as `testing/FR-1234/S1` does

#### Scenario: main keeps moving {#testing/FR-1316/S4}
- **GIVEN** the checkout of S1 and a refresh command after which `origin/main` has moved again, three times in a row
- **WHEN** `mix prepush` starts
- **THEN** it refreshes twice, refuses before any step on the third behind base, and exits non-zero
