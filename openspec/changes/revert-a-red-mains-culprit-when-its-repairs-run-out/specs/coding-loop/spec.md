## ADDED Requirements

### Requirement: `coding-loop/FR-2010` - spent repairs revert a single culprit

When the repairs of a red head of `main` are spent (`coding-loop/FR-920`) and
the culprit search names exactly one landing, the steward SHALL push one
commit reverting that landing's commits onto `main` through the train queue's
hotfix path, and SHALL reopen that landing's change with a task naming the
failing tests and the revert commit. When the search names no landing or
more than one, the steward SHALL revert nothing and SHALL keep the
orchestrator item of `coding-loop/FR-920`.

#### Scenario: one culprit is reverted {#coding-loop/FR-2010/S1}
- **GIVEN** a red head H whose repairs are spent and whose culprit search names landing L alone
- **WHEN** the steward passes over H
- **THEN** `main` holds one commit reverting L's commits, and L's change has an open task naming the failing tests and that commit

#### Scenario: no single culprit reverts nothing {#coding-loop/FR-2010/S2}
- **GIVEN** a red head H whose repairs are spent and whose culprit search names two landings
- **WHEN** the steward passes over H
- **THEN** `main` is unchanged and the orchestrator item for H stays open

### Requirement: `coding-loop/FR-2011` - a revert is bounded and recorded

The steward SHALL push at most one revert per red head, SHALL NOT revert a
revert whose own verdict is red but SHALL open the orchestrator item for it,
and SHALL write one decision row per revert naming the head, the culprit, the
failing tests and the revert commit.

#### Scenario: a red revert is not reverted {#coding-loop/FR-2011/S1}
- **GIVEN** a revert R pushed for head H, and R's verdict is red
- **WHEN** the steward passes over R
- **THEN** no further revert is pushed and an orchestrator item names R

#### Scenario: a revert leaves one decision row {#coding-loop/FR-2011/S2}
- **GIVEN** the revert of S1 of `coding-loop/FR-2010`
- **WHEN** the steward has pushed it
- **THEN** the decision log holds one row naming H, L, the failing tests and the revert commit
