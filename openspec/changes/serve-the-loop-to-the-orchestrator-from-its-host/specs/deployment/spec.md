## ADDED Requirements

### Requirement: `deployment/FR-554` - the loop host admits the orchestrator's key to loop commands only

The loop host role SHALL write each public key of
`lagrange_loop_orchestrator_keys` (default none) into the loop owner's
authorized keys with `restrict,command="/usr/local/bin/lagrange-loop
--ssh"`. `lagrange-loop --ssh` SHALL run `$SSH_ORIGINAL_COMMAND` only when
it starts with `lagrange-loop `, and SHALL refuse any other command,
exiting non-zero with one line naming the commands it runs. `hosts check`
of `coding-loop/FR-404` SHALL read a host through `lagrange-loop status
--json`, so it works through such a key.

#### Scenario: one key, one restricted line {#deployment/FR-554/S1}
- **GIVEN** `lagrange_loop_orchestrator_keys` holding one key
- **WHEN** the role's authorized-keys task is rendered
- **THEN** the loop owner's authorized keys hold the key once, prefixed `restrict,command="/usr/local/bin/lagrange-loop --ssh"`

#### Scenario: only loop commands run through the key {#deployment/FR-554/S2}
- **GIVEN** the dispatcher and a stub `lagrange-loop` on `PATH`
- **WHEN** it runs with `SSH_ORIGINAL_COMMAND` set to `lagrange-loop mcp --root /d`, then to `rm -rf /d`
- **THEN** the first runs the stub with those arguments, and the second exits non-zero naming `lagrange-loop` and runs nothing
