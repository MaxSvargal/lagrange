## ADDED Requirements

### Requirement: `platform/FR-278` - the pushed-ref check reads the remote whatever git configuration it inherits

The pushed-ref check of `platform/FR-272` SHALL list the branches and tags
of the pin's `git:` URL with every `GIT_CONFIG_COUNT` redirect it
inherits cleared, so a run started by another `mix lagrange.upgrade`
(the hand-off) reads the same remote as the run that started it.

#### Scenario: a handed-off run accepts the remote's main {#platform/FR-278/S1}
- **GIVEN** the fixture product of `platform/FR-272/S2`, and the task started as a child process whose environment sets `GIT_CONFIG_COUNT=1`, `GIT_CONFIG_KEY_0=url.<checkout>.insteadOf` and `GIT_CONFIG_VALUE_0=<remote>`, where the checkout holds C on no branch
- **WHEN** `mix lagrange.upgrade C --handed-off` runs in that child
- **THEN** it exits 0, the pin names C, and the output holds no "is on no branch or tag"
