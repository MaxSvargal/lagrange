## ADDED Requirements

### Requirement: `coding-loop/FR-1876` - a launch the account's window cannot hold is deferred

Before a loop turn or a lane starts on an account, `Lagrange.Loop.LaunchWindow` SHALL read the account's remaining 5-hour window from its last reported use (`Lagrange.Loop.LimitHold.uses/0`) and the usage records of its turns in the window, and SHALL compare it with the expected token cost of the launch (the brief's `session_tokens`, else the median of the account's last 10 launches of the same task kind). A launch that does not fit SHALL be deferred until the window's reset with its reason and reset time in the loop's status, or refused with a nonzero exit when the caller asks. A window that cannot be read SHALL NOT defer a launch. A running turn SHALL never be cut.

#### Scenario: a launch past the window waits for the reset {#coding-loop/FR-1876/S1}
- **GIVEN** an account whose last use row reports 0.9 of its window, a brief of 400000 tokens and a window of 1000000 tokens resetting at T
- **WHEN** the launch is asked
- **THEN** no turn starts, the launch is recorded as deferred until T with the reason, and the pass after T starts it

#### Scenario: an unreadable window launches as before {#coding-loop/FR-1876/S2}
- **GIVEN** an account with no use row and no usage record in the last 5 hours
- **WHEN** the launch is asked
- **THEN** the launch starts

### Requirement: `coding-loop/FR-1877` - mechanical work takes sonnet when the window is short

When the briefed model does not fit the remaining window of an account and the task is mechanical (draft, merge, id or doc work), the launch SHALL use sonnet when sonnet's scaled cost fits, and SHALL record the chosen model in the launch record. A task that is not mechanical SHALL be deferred by `coding-loop/FR-1876`.

#### Scenario: a short window moves a mechanical task to sonnet {#coding-loop/FR-1877/S1}
- **GIVEN** a window that holds a sonnet launch but not an opus one, one mechanical and one coding task briefed for opus
- **WHEN** both launches are asked
- **THEN** the mechanical task starts on sonnet with the record naming the model, and the coding task is deferred

### Requirement: `coding-loop/FR-1878` - the operator is told once per window that launches are deferred

The health pass SHALL raise one alert item per account and window, keyed by the account and the window's reset, while a launch is deferred in it, naming the account, the count of deferred launches and the reset. A later deferral in the same window SHALL change the item's count, not open another. The item SHALL resolve when the window resets.

#### Scenario: three deferrals in a window are one alert {#coding-loop/FR-1878/S1}
- **GIVEN** three launches deferred on one account in one window
- **WHEN** the health pass runs twice
- **THEN** one item exists, naming three launches and the reset, and after the reset it resolves
