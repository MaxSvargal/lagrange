## ADDED Requirements

### Requirement: `platform/FR-270` - a fetching step of `mix lagrange.upgrade` ends at a deadline and says what hung

`mix lagrange.upgrade` SHALL run its `deps.update` and `deps.get` steps under a deadline, default 600 seconds, set by `--step-timeout SECONDS` (0 disables), kill the step's whole process tree when it is reached, and report the step as failed with the step's name, the deadline and `git or network`; the task's restore after a failed step SHALL still run. A step's git and Hex fetches SHALL never wait on a credential prompt. See design D3.

#### Scenario: a stalled fetch ends at the deadline {#platform/FR-270/S1}
- **WHEN** `deps.update` produces no exit within `--step-timeout`
- **THEN** the step is failed, its output names `deps.update`, the deadline and `git or network`, no process of the step remains, and `mix.exs`, `mix.lock` and `deps/lagrange` are restored

#### Scenario: a zero timeout waits as before {#platform/FR-270/S2}
- **WHEN** `--step-timeout 0` is given and a step takes longer than the default
- **THEN** the step runs to its own exit

#### Scenario: a missing credential fails at once {#platform/FR-270/S3}
- **WHEN** a fetch reaches a remote that asks for a username
- **THEN** the step fails with git's error and does not wait
