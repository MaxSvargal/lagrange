## ADDED Requirements

### Requirement: `coding-loop/FR-655` - a rehearsal the local database locks runs on the handback host

When `mix lagrange.loop rehearse` runs without `--on` and every preflight finding of a change is a migration lock that was not granted within the preflight's timeout, the command SHALL rehearse that change on the handback host of `.gatehouse.exs` as `--on HOST` does, SHALL print `rehearse: local loop database locked (TABLE); rehearsing NAME on HOST`, and SHALL write the record the host returns. A change with any other finding SHALL fail locally as today. With `loop: [rehearse_on: :handback]` the command SHALL rehearse on the handback host without a local attempt. With no handback host it SHALL fail naming the lock and `--on HOST`.

#### Scenario: a lock falls back {#coding-loop/FR-655/S1}
- **GIVEN** a local loop database whose table `task_runs` a live loop holds, and a handback host
- **WHEN** `mix lagrange.loop rehearse x` runs
- **THEN** it prints the fallback line naming `task_runs`, x and the host, and the record of x is the host's

#### Scenario: another finding does not fall back {#coding-loop/FR-655/S2}
- **GIVEN** a change whose preflight fails on a missing tool and a handback host
- **WHEN** the command runs
- **THEN** it fails locally naming the tool, and no SSH command ran

#### Scenario: no handback host {#coding-loop/FR-655/S3}
- **GIVEN** the lock of S1 and no `handback:` setting
- **WHEN** the command runs
- **THEN** it fails naming the lock and `--on HOST`

### Requirement: `coding-loop/FR-656` - a pure archive move is not judged again

The rehearsal selection of `mix lagrange.loop rehearse --stale` and the `loop.rehearsal` step SHALL NOT judge a change whose only paths in the diff from the fork are renames with no content change from `openspec/changes/NAME/` into one `openspec/changes/archive/DATE-NAME/`, when its record's last outcome is converged, and SHALL print `loop.rehearsal: NAME archived by a pure move, its record is not judged again`. A change with any added, modified or partly similar path inside its archived directory SHALL be judged as any other change.

#### Scenario: a pure move is not judged {#coding-loop/FR-656/S1}
- **GIVEN** a branch that changes an accounting file and archives x by a rename with no content change, x's record naming an older tree with outcome converged
- **WHEN** `--stale` selects and the step runs
- **THEN** x is not selected, the step prints the pure move line for x and does not fail on it, and x's archived `rehearsal.txt` is unchanged

#### Scenario: a move plus an edit is judged {#coding-loop/FR-656/S2}
- **GIVEN** the branch of S1 where the archive commit also edits `tasks.md` inside x's archived directory
- **WHEN** `--stale` selects and the step runs
- **THEN** x is selected and the step judges its record against the tree
