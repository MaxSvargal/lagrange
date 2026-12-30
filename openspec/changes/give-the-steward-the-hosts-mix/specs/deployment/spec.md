## ADDED Requirements

### Requirement: `deployment/FR-12306` - the steward's commands go through the mix of the loop host

On a loop host with a check host the role SHALL give the account of the steward the mix of the loop host (`deployment/FR-1676`) in its `~/.local/bin`, as it gives it to each loop account, so that a `mix` the steward's pass starts by name (`coding-loop/FR-12438`) is that mix also behind `mise exec`. On a loop host without a check host the role SHALL leave the account's `~/.local/bin` as it is.

#### Scenario: a mix the steward starts is the host's {#deployment/FR-12306/S1}
- **GIVEN** a loop host with a check host, converged with the steward enabled
- **WHEN** the steward's account starts `mix` with its `~/.local/bin` in front and the toolchain's directory after it
- **THEN** the mix of the loop host runs, not the toolchain's

#### Scenario: a host with no check host keeps the plain mix {#deployment/FR-12306/S2}
- **GIVEN** a loop host with no check host, converged with the steward enabled
- **WHEN** the steward's account starts `mix`
- **THEN** the toolchain's mix runs
