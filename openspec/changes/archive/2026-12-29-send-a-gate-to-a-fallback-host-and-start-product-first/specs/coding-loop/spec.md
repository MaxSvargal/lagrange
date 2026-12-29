## ADDED Requirements

### Requirement: `coding-loop/FR-10185` - a gate on a remote seat holds no local share

While a loop's gate runs on a remote seat, the runner SHALL record the loop's
phase as `remote`, and as `gate` again when the run comes back to this host.
The watch SHALL count a loop in phase `remote` neither against the machine's
turn limit nor against its memory bound (`coding-loop/FR-724`), and its wait
line at the limit SHALL name them as `N gating on a remote seat`.

#### Scenario: remote gates leave room {#coding-loop/FR-10185/S1}
- **GIVEN** a turn limit of 12, a memory bound of 8, two loops in a turn and six whose gates run on a remote seat
- **WHEN** the watch ticks
- **THEN** it starts a loop and names no memory bound

### Requirement: `coding-loop/FR-10186` - a product change starts first

Among changes of one priority, the watch's start order (`coding-loop/FR-934`)
SHALL put a change whose `.openspec.yaml` `level` is `product` before a change
of any other level, ahead of the count of waiting work and the id.

#### Scenario: product before tooling at the limit {#coding-loop/FR-10186/S1}
- **GIVEN** two approved changes of priority 1, `a` of level `process` and `b` of level `product`, and a limit of one loop
- **WHEN** the watch decides
- **THEN** `b` starts and `a` waits on the limit
