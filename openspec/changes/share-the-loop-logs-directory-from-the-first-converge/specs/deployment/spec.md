## ADDED Requirements

### Requirement: `deployment/FR-407` - the loop account's logs directory has one state a converge reaches and keeps

The `loop_host` play SHALL create the account's logs directory (`lagrange_loop_logs_dir`) from its prepush and lane-gate tasks with group `lagrange_loop_group` and mode 2775 when the account has pool users (a `lagrange_loop_claude_accounts` row with a `user`), the state the task that shares the checkout's directory with the loop group sets, and with the account's own group and mode 0755 otherwise. A second converge SHALL report no change for the logs directory. The directory above the prepush clones and the one above the lane-gate clones SHALL keep the account's group and mode 0755.

#### Scenario: an account with pool users gets the shared logs directory once {#deployment/FR-407/S1}
- **GIVEN** an account whose loop has a pool user, a prepush repository and a lane-gate repository, and a checkout under the same parent as the logs directory
- **WHEN** the loop play converges, and then converges again
- **THEN** the logs directory has group `lagrange_loop_group` and mode 2775 after the first converge, the second converge reports no change for it from the prepush, lane-gate and share tasks, and `~/prepush` and `~/lane-gate` stay 0755

#### Scenario: an account without pool users keeps a private logs directory {#deployment/FR-407/S2}
- **GIVEN** an account whose loop has no pool user and a prepush repository
- **WHEN** the loop play converges, and then converges again
- **THEN** the logs directory has the account's group and mode 0755, and the second converge reports no change for it
