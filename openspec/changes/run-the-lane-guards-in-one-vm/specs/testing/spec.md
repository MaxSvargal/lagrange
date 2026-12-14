## ADDED Requirements

### Requirement: `testing/FR-2170` - the lane guards run in one `mix gatehouse.step`

`mix gatehouse.step NAME,NAME...` SHALL run each named step in one VM, print each step's report as a run of that step alone prints it, and exit 1 when any step blocks. It SHALL refuse step arguments and `--files` with a name list. The `pre-commit` hook of `testing/FR-2064` and the plugin's `precommit.sh` SHALL run the `readonly` and `test_integrity` guards as one `mix gatehouse.step readonly,test_integrity`, and each refusal SHALL name every guard that blocked.

#### Scenario: one run gives the verdicts of two {#testing/FR-2170/S1}
- **GIVEN** fixture lane trees that are clean, edit a `readonly:` path, drop an assertion from a test, and do both
- **WHEN** `readonly`, `test_integrity` and `readonly,test_integrity` each run with `GATEHOUSE_ACTOR=agent`
- **THEN** on each tree the one run's exit status is the larger of the two and its report lines are the two runs' report lines in order

#### Scenario: a lane commit starts one guard run {#testing/FR-2170/S2}
- **GIVEN** a fixture checkout with the gatehouse hooks on branch `lane/x`
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** the hook called `mix gatehouse.step` once, as `gatehouse.step readonly,test_integrity`

### Requirement: `testing/FR-2171` - the lane guards start in the recorded gate environment

When `Gatehouse.Gates.in_gate_env/4` re-runs a task in the environment `cli/0` declares for `precommit`, it SHALL record that environment in `<git common dir>/gatehouse/gate_env`. When `MIX_ENV` is unset, the `pre-commit` hook of `testing/FR-2064` SHALL start its guard run with `MIX_ENV` set to the recorded environment and `GATEHOUSE_GATE_ENV_GUESS` set. A run that starts so SHALL run in place when `cli/0` declares that environment, SHALL re-run in the declared environment when `cli/0` declares another, and SHALL re-run with `MIX_ENV` unset, and remove the record, when `cli/0` declares none, so every verdict comes from the environment the run takes without the record.

#### Scenario: a rerun records its environment {#testing/FR-2171/S1}
- **GIVEN** a project whose `cli/0` declares `prod` for `precommit`, and a run in `test`
- **WHEN** `in_gate_env/4` runs a task
- **THEN** the task re-runs with `MIX_ENV=prod` and `gate_env` holds `prod`

#### Scenario: a right guess runs in place {#testing/FR-2171/S2}
- **GIVEN** a project whose `cli/0` declares the current environment, and `GATEHOUSE_GATE_ENV_GUESS` set
- **WHEN** `in_gate_env/4` runs a task
- **THEN** the task runs in this VM, no `mix` starts, and `GATEHOUSE_GATE_ENV_GUESS` is unset for what it starts

#### Scenario: a guess with nothing declared reruns as by name {#testing/FR-2171/S3}
- **GIVEN** a project whose `cli/0` declares nothing, a `gate_env` record, and `GATEHOUSE_GATE_ENV_GUESS` set
- **WHEN** `in_gate_env/4` runs a task
- **THEN** the task re-runs with `MIX_ENV` unset and the record is removed

#### Scenario: the hook starts the guards in the recorded environment {#testing/FR-2171/S4}
- **GIVEN** a fixture checkout with the gatehouse hooks on branch `lane/x` and `gate_env` holding `test`
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent` and `MIX_ENV` unset
- **THEN** `mix gatehouse.step readonly,test_integrity` ran with `MIX_ENV=test` and `GATEHOUSE_GATE_ENV_GUESS=1`
