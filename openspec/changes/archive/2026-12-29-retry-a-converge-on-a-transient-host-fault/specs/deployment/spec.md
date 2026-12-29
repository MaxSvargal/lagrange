## ADDED Requirements

### Requirement: `deployment/FR-9342` - a converge refuses a pin its source does not hold before any host step

Before any host step, in every mode including `--check` and `--dry-run`,
`mix host.converge` SHALL ask the source of the `lagrange` pin of `mix.lock`
whether it holds the pinned commit: a local path with `git cat-file`, a URL with
`git ls-remote` and, when no ref the source lists names the commit, a shallow
fetch of that commit into a scratch repository under `_build/lagrange/`. When
the source answers and does not hold the commit, the converge SHALL print one
`fail pin-source` row naming the source and the commit, run no
`ansible-playbook`, and exit non-zero. When it holds the commit, an
`ok pin-source` row SHALL name both and the converge goes on. A source that
does not answer SHALL give a `warn pin-source` row and SHALL NOT stop the
converge. A repository with no git `lagrange` pin SHALL skip the preflight.

#### Scenario: a source without the pinned commit runs no play {#deployment/FR-9342/S1}
- **GIVEN** a host repository whose `mix.lock` pins `lagrange` to a commit its source neither lists in `git ls-remote` nor serves by fetch
- **WHEN** `mix host.converge` runs with a fake runner
- **THEN** the output holds exactly one `fail` row, `fail pin-source URL does not hold the pin SHA`, the task exits non-zero, and the runner records no `ansible-playbook` call

#### Scenario: a source with the pinned commit runs the play {#deployment/FR-9342/S2}
- **GIVEN** the repository of S1 whose source lists the pinned commit, or serves it by fetch
- **WHEN** `mix host.converge` runs with a fake runner
- **THEN** the output holds `ok pin-source URL holds the pin SHA` and the runner records the play

### Requirement: `deployment/FR-9343` - a converge reruns a play that a transient host fault stopped

`mix host.converge` SHALL run `ansible-playbook` with `ANSIBLE_SSH_RETRIES` and
`ANSIBLE_TIMEOUT` set in its environment unless the caller's environment sets
them. When the play exits 4 (a host unreachable), or exits non-zero with output
that names a connection reset or a timeout waiting for the privilege escalation
prompt, the converge SHALL rerun the play, at most two times, printing before
each rerun a `retry` row that names the attempt, the exit status and the fault.
A play that exits non-zero without such a fault SHALL NOT be rerun. When the
third run still exits with a transient fault, the `fail converge` row SHALL name
the exit status, the number of runs and the fault.

#### Scenario: two unreachable runs then a clean one converge {#deployment/FR-9343/S1}
- **GIVEN** a fake runner whose play exits 4 twice and then 0
- **WHEN** `mix host.converge` runs
- **THEN** the runner records three plays, the output holds two `retry` rows naming the unreachable fault and `ok converge converged`

#### Scenario: a task failure fails at once {#deployment/FR-9343/S2}
- **GIVEN** a fake runner whose play exits 2 with output naming no transient fault
- **WHEN** `mix host.converge` runs
- **THEN** the runner records one play, no `retry` row prints and the task exits non-zero with `ansible-playbook exited 2`

#### Scenario: three unreachable runs fail with the fault named {#deployment/FR-9343/S3}
- **GIVEN** a fake runner whose play always exits 4
- **WHEN** `mix host.converge` runs
- **THEN** the runner records three plays, two `retry` rows print, and the `fail converge` row names exit 4, three runs and the unreachable fault
