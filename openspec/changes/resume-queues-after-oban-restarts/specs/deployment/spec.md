## ADDED Requirements

### Requirement: `deployment/FR-2219` - a restarted job engine resumes its queues

A release started with paused queues that has resumed them SHALL resume them again when its Oban instance restarts paused, unless it is holding for a sibling or draining.

#### Scenario: a resumed release runs its queue again after its Oban restarts paused {#deployment/FR-2219/S1}
- **GIVEN** a release whose drain resumed its paused queue
- **WHEN** its Oban instance is killed and restarts with the queue paused
- **THEN** a job inserted after the restart runs
