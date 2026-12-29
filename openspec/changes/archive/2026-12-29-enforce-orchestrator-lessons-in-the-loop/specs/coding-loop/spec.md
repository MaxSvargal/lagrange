## ADDED Requirements

### Requirement: `coding-loop/FR-1896` - an orchestrator's hold names its lift condition

`mix lagrange.loop pause` with `--by orchestrator`, on a loop, a change, a
stream or `--unprioritized`, SHALL refuse unless it carries `--lift TEXT`
(a non-blank condition in words) or an `--until-event` of
`coding-loop/FR-906`, and the refusal SHALL name both flags and place no
hold. The hold SHALL keep the lift text, and `status` SHALL print it beside
the hold. A pause `--by person` SHALL keep its optional reason and need no
lift condition.

#### Scenario: an orchestrator pause with no lift condition is refused {#coding-loop/FR-1896/S1}
- **GIVEN** a loop database with no holds
- **WHEN** `mix lagrange.loop pause --change C --by orchestrator --reason "load"` runs
- **THEN** it exits non-zero naming `--lift` and `--until-event`, and no hold exists

#### Scenario: the lift text is kept and shown {#coding-loop/FR-1896/S2}
- **WHEN** `mix lagrange.loop pause --change C --by orchestrator --lift "load below 32"` runs, then `status`
- **THEN** the hold on C stands and `status` prints `load below 32` on its line

#### Scenario: a person's pause needs none {#coding-loop/FR-1896/S3}
- **WHEN** `mix lagrange.loop pause --change C --by person` runs
- **THEN** it exits 0 and the hold stands

### Requirement: `coding-loop/FR-1897` - a print-mode agent session keeps its background work

The settings layer the loop writes for an agent session SHALL set, in its
`env`, the client's background wait ceiling for print-mode sessions
(`CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS`) to `0`, beside
`BASH_DEFAULT_TIMEOUT_MS` and `BASH_MAX_TIMEOUT_MS`, so that a session is
not stopped while a backgrounded command or sub-agent it started still
runs. A product setting that names the key SHALL win.

#### Scenario: the layer carries the ceiling {#coding-loop/FR-1897/S1}
- **WHEN** the settings layer is rendered with no product override
- **THEN** its `env` sets `CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS` to `0` and keeps both Bash timeouts

#### Scenario: a product override wins {#coding-loop/FR-1897/S2}
- **GIVEN** product settings that set `CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS` to `600000`
- **WHEN** the settings layer is rendered
- **THEN** its `env` carries `600000`

### Requirement: `coding-loop/FR-1898` - a plan bridge names the change that retires it

`mix lagrange.loop plan add ID --bridge TEXT` of `coding-loop/FR-876`
SHALL require `--retired-by CHANGE` naming a change directory under
`openspec/changes/` of the base that is not archived, and SHALL refuse
otherwise, naming the flag. `plan list` SHALL print the retiring change on
each bridge line and a `warning:` line for an open bridge whose retiring
change is archived on the base.

#### Scenario: a bridge with no retiring change is refused {#coding-loop/FR-1898/S1}
- **WHEN** `mix lagrange.loop plan add p1 --due 2030-01-01T00:00Z --bridge "requeue by hand"` runs
- **THEN** it exits non-zero naming `--retired-by`, and no plan item exists

#### Scenario: a bridge outliving its change is flagged {#coding-loop/FR-1898/S2}
- **GIVEN** an open bridge `p1` retired by change X, and X archived on the base
- **WHEN** `mix lagrange.loop plan list` runs
- **THEN** it prints one `warning:` line naming `p1` and X

### Requirement: `coding-loop/FR-1899` - the orchestrator brief marks silent writers

`mix lagrange.loop brief --orchestrator` and the MCP tool `brief` SHALL
print, for each person and surface that wrote a ledger entry
(`coding-loop/FR-196`, `FR-197`), the age of its last write, and SHALL
label one whose last write is older than 24 hours
`history, not a live peer`.

#### Scenario: an old writer is labelled {#coding-loop/FR-1899/S1}
- **GIVEN** ledger entries by person `a` written 3 days ago and by person `b` written 1 hour ago
- **WHEN** the orchestrator brief is printed
- **THEN** the line for `a` reads `history, not a live peer` and the line for `b` does not
