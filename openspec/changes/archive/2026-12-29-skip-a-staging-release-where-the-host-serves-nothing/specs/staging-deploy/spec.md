## ADDED Requirements

### Requirement: `coding-loop/FR-1987` - a staging release is skipped where the host serves nothing

With `loop: [staging: [release: [...]]]` set and no `/usr/local/sbin/lagrange-serve` on the machine, the staging deploy of `coding-loop/FR-045` SHALL return `:off` before the stability check, any prepush, build or hold.

#### Scenario: a host without the serve script {#coding-loop/FR-1987/S1}
- **GIVEN** a release staging setting, a stable head and no `lagrange-serve` on the machine
- **WHEN** the watch ticks
- **THEN** staging is `:off`, no command runs and no hold is set
