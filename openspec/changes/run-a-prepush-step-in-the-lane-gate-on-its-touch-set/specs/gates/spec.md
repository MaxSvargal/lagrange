## ADDED Requirements

### Requirement: `gates/FR-089` - a prepush step a product lists also runs in the lane gate on its touch set

A product's `.gatehouse.exs` MAY hold `lane_steps:`, a list of entries
`{name, touch: [glob]}`. `mix gatehouse.lane.steps` SHALL refuse, naming
the product's prepush steps, an entry whose `name` is not verbatim one
step of the product's prepush: an entry of its `prepush` alias when its
gate module bridges to the aliases, else a step name of
`Gatehouse.Gates.steps(:prepush)`. For each entry it SHALL compute the
paths changed from the merge base of HEAD and the base to HEAD, run the
step with the same command and arguments the prepush runs when a changed
path matches one of its `touch:` globs (or when it has no `touch:`), and
report it `unaffected` otherwise. It SHALL exit 1 when a step it ran is
red, printing that step's findings. `lagrange-lane-gate REPO precommit`
SHALL run it after a green `mix precommit`, within the same wall time.
The pre-commit hook and `mix gatehouse.run precommit` SHALL NOT run it.
An absent or empty `lane_steps:` SHALL change nothing.

#### Scenario: a touched prepush step runs and its red fails the lane {#gates/FR-089/S1}
- **GIVEN** a fixture product whose prepush alias holds `fixture.check`, failing, and whose `lane_steps:` is `[{"fixture.check", touch: ["lib/**"]}]`, on a branch that changes `lib/a.ex`
- **WHEN** `mix gatehouse.lane.steps` runs
- **THEN** it runs `mix fixture.check`, prints its findings and exits 1

#### Scenario: an untouched step is unaffected {#gates/FR-089/S2}
- **GIVEN** the same product on a branch that changes only `docs/a.md`
- **WHEN** `mix gatehouse.lane.steps` runs
- **THEN** it reports `fixture.check` `unaffected`, runs nothing and exits 0

#### Scenario: a step outside the prepush is refused {#gates/FR-089/S3}
- **GIVEN** a product whose `lane_steps:` names `fixture.check --quick` while its prepush alias holds `fixture.check`
- **WHEN** `mix gatehouse.lane.steps` runs
- **THEN** it exits 1 naming the entry and the product's prepush steps, and runs nothing

#### Scenario: the lane gate runs the lane steps after precommit, the hook does not {#gates/FR-089/S4}
- **GIVEN** the lane gate script and a fixture seat whose `mix precommit` passes
- **WHEN** `lagrange-lane-gate REPO precommit` runs, and separately the fixture's pre-commit hook runs
- **THEN** the gate runs `mix gatehouse.lane.steps` after `mix precommit` and its exit is the gate's, and the hook runs no lane step

### Requirement: `gates/FR-090` - prepush-only reds are counted with their queue minutes

When a prepush ends red and each of its red steps is neither a precommit
step of the product nor a `lane_steps:` entry the branch touched, the
gatehouse SHALL append the event `prepush_only_red` to `Gatehouse.Events`
with the red step names as keys and `queued_s`, the seconds from
`GATEHOUSE_QUEUED_AT` when set, else from the heavy run's enqueue, to the
verdict. `mix gatehouse.lane.steps --report [--days N]` SHALL print, per
ISO week of the last N days (default 28), the count of those events and
their queue minutes, and per step name the same two numbers.

#### Scenario: a red on a prepush-only step is recorded {#gates/FR-090/S1}
- **GIVEN** a fixture product whose prepush ends red on `fixture.check` alone, a step outside its precommit, with `GATEHOUSE_QUEUED_AT` 1200 s before the verdict
- **WHEN** the prepush records its verdict
- **THEN** the events file holds one `prepush_only_red` with key `fixture.check` and `queued_s` 1200

#### Scenario: a red that precommit also judges is not recorded {#gates/FR-090/S2}
- **GIVEN** the same product whose prepush ends red on `format`, a precommit step, and on `fixture.check`
- **WHEN** the prepush records its verdict
- **THEN** no `prepush_only_red` event is appended

#### Scenario: the report sums per week {#gates/FR-090/S3}
- **GIVEN** an events file with two `prepush_only_red` events in one ISO week, `queued_s` 1050 and 2442, on `fixture.check`
- **WHEN** `mix gatehouse.lane.steps --report --days 7` runs
- **THEN** it prints that week with count 2 and 58 minutes, and `fixture.check` with count 2 and 58 minutes
