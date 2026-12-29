## ADDED Requirements

### Requirement: `coding-loop/FR-667` - a loop that cannot be placed ends as a recorded failure

When a loop's worktree cannot be created, prepared, or given its changes' branches, the runner SHALL record a `worktree_failed` event with the reason, SHALL finish the loop `failed` with an empty `worktree`, and SHALL record `loop_ended`. It SHALL NOT crash.

#### Scenario: a start from a gone branch or a failed prepare is a failed loop {#coding-loop/FR-667/S1}
- **GIVEN** a loop started `--from` a branch that no longer exists, or one whose worktree does not prepare
- **WHEN** the runner places it
- **THEN** the loop ends `failed`, its `worktree_failed` event names the reason, and `loop_ended` records `failed`

## MODIFIED Requirements

### Requirement: `coding-loop/FR-324` - a crash has a class, platform or change

`Watch.guarded/5` SHALL record, with the `crashed` event and on the loop,
a `class`. The class SHALL be `platform` when the exception is an
`UndefinedFunctionError`, a `FunctionClauseError`, a `KeyError` or a
`:badfun` error whose first stacktrace frame is a module of the Lagrange packages, when the run's
process ended with reason `:killed`, when the loop's unit ended with
result `oom-kill` or `signal` (`coding-loop/FR-273`), or when the
exception or exit reason is `:enospc` or its message holds `no space
left on device` in any case. Every other exception SHALL be class
`change`. A crash of class `change` SHALL end the loop `failed`; the
watch SHALL start the change again only as `coding-loop/FR-665` retries
a failed change, or once `resume --change` hands it back
(`coding-loop/FR-609`).

#### Scenario: an undefined loop function is a platform crash {#coding-loop/FR-324/S1}
- **GIVEN** a run that raises `UndefinedFunctionError` for `Lagrange.Loop.Git.start_point/3`
- **WHEN** `Watch.guarded/5` rescues it
- **THEN** the `crashed` event and the loop carry class `platform`

#### Scenario: any other exception is a crash on merits {#coding-loop/FR-324/S2}
- **GIVEN** a run that raises `RuntimeError` "boom"
- **WHEN** `Watch.guarded/5` rescues it
- **THEN** the class is `change`, the loop is `failed`, and the next tick starts nothing and its wait line names when the change retries (`coding-loop/FR-665`)

#### Scenario: a missing key in a loop module is a platform crash {#coding-loop/FR-324/S3}
- **GIVEN** a run that raises `KeyError` for key `:proofs` with first frame `Lagrange.Loop.Preflight.shared/2`
- **WHEN** `Watch.guarded/5` rescues it
- **THEN** the `crashed` event and the loop carry class `platform`

#### Scenario: a full disk is a platform crash {#coding-loop/FR-324/S4}
- **GIVEN** one run that raises `File.Error` with reason `:enospc`, and another that raises a `RuntimeError` whose message holds `fatal: write error: No space left on device`
- **WHEN** `Watch.guarded/5` rescues each
- **THEN** both `crashed` events and both loops carry class `platform`

