## ADDED Requirements

### Requirement: `agents/FR-547` — a fork the product cannot link is a history fork, and says why

When a fork carries a run's open question and the product's `on_fork/3` refuses to link its rows, the fork SHALL still be made as a history fork with no run, and the refusal's reason SHALL be logged.

#### Scenario: the product refuses to link a fork {#agents/FR-547/S1}

- **GIVEN** a run parked at a gate, whose lifecycle's `on_fork/3` returns an error
- **WHEN** the thread is forked at that run
- **THEN** the fork returns `{:ok, %{thread: thread, run: nil}}`, the new thread holds no run, and the log names the run and the reason
