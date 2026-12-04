## ADDED Requirements

### Requirement: `coding-loop/FR-1988` - a pushing host pushes a run's branch to the mirror after each task commit

On a host whose loop config holds `push: true` and whose `origin` is the
mirror on that host, the runner SHALL push the run's branch
`loop/<change>/<run>` to `origin` after each successful task commit, with
a lease on the sha it pushed last. A failed push SHALL be recorded as a
`branch_push_failed` event naming the sha, SHALL NOT park the run, and
SHALL be carried by the next commit's push. A host without `push: true`
SHALL push nothing.

#### Scenario: the mirror holds each task commit {#coding-loop/FR-1988/S1}
- **GIVEN** a pushing host whose `origin` is a local bare repository, and a change of two tasks
- **WHEN** the loop commits task 1.1 and stops before task 1.2
- **THEN** `origin` holds `loop/<change>/<run>` at the commit of task 1.1

#### Scenario: a failed push does not park the run {#coding-loop/FR-1988/S2}
- **GIVEN** the host of S1 whose `origin` refuses the first push
- **WHEN** the loop commits task 1.1 and then task 1.2
- **THEN** a `branch_push_failed` event names the commit of 1.1, the run goes on, and `origin` holds the branch at the commit of 1.2

#### Scenario: a host that does not push {#coding-loop/FR-1988/S3}
- **GIVEN** the change of S1 on a host without `push: true`
- **WHEN** the loop commits task 1.1
- **THEN** `origin` holds no `loop/` branch
