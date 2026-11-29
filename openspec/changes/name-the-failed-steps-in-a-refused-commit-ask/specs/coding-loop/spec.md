## ADDED Requirements

### Requirement: `coding-loop/FR-1597` - a refused task commit's ask names the failed steps

The ask the runner parks on when the hook refuses a task commit SHALL name each failed step of the hook's output with its first finding line and SHALL include the hook's closing lines (tree, exit code, log path, fix line). It SHALL NOT be made of the first lines of an umbrella build, such as `==> app` headers. When the output names no step, the ask SHALL carry its last five lines.

#### Scenario: a failed step is in the ask {#coding-loop/FR-1597/S1}
- **GIVEN** a hook that prints six `==> app` headers, then `registries FAILED` with a finding, then its closing line
- **WHEN** the runner parks the refused commit
- **THEN** the ask holds `registries` and its finding and no `==>` line

#### Scenario: a step-less refusal shows its tail {#coding-loop/FR-1597/S2}
- **GIVEN** a `commit-msg` hook that prints eight lines and names no step
- **WHEN** the runner parks the refused commit
- **THEN** the ask holds the last five of them
