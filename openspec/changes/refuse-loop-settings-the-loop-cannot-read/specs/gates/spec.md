## ADDED Requirements

### Requirement: `gates/FR-2001` - a commit whose settings the running code refuses is refused

A gate step `settings` SHALL run on a diff that changes `.gatehouse.exs` and SHALL load the file with the running code
and each extension's validation (`Gatehouse.Config.check/1`); a file that does not load SHALL fail the step with the
file's path and the refusal's message. The product preset's precommit SHALL hold the step.

#### Scenario: an unknown key is refused with its name {#gates/FR-2001/S1}
- **GIVEN** a `.gatehouse.exs` holding `[no_such_setting: true]`
- **WHEN** the `settings` step's check reads it
- **THEN** it fails naming the file and `no_such_setting`, and a `[]` file passes

#### Scenario: a reviewer on the coder's model is refused {#gates/FR-2001/S2}
- **GIVEN** a `.gatehouse.exs` whose `loop:` sets `models: [coder: "opus", reviewer: "opus", fallback: "sonnet"]`
- **WHEN** the check reads it with `Lagrange.Loop.Config` loaded
- **THEN** it fails with Config's message "[models: [reviewer:]] and [models: [coder:]] both run on opus"
