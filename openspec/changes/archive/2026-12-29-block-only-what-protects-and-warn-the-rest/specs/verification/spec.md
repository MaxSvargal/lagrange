## ADDED Requirements

### Requirement: `verification/FR-9189` - Cyrillic in code warns and refuses nothing

With `text: [cyrillic: [code: :warn]]` in `.gatehouse.exs`, the `text` step SHALL name each file under `lib/`, `test/`, `config/`, `packages/*/lib/` or `packages/*/test/` holding Cyrillic, with its first line, as an advisory finding that fails no step; it SHALL judge no other file.

#### Scenario: code warns, specs and docs are not judged {#verification/FR-9189/S1}
- **GIVEN** `text: [cyrillic: [code: :warn]]` and Cyrillic in `lib/a.ex`, `packages/p/test/b_test.exs`, `docs/guide.md`, an OpenSpec spec and a priv text file
- **WHEN** the `text` step runs
- **THEN** it names `lib/a.ex:1` and `packages/p/test/b_test.exs:2` as advisory findings and no other file, and no finding blocks

### Requirement: `verification/FR-9190` - a commit message is judged only where the product forbids Cyrillic

`Gatehouse.MessageCheck` SHALL judge the messages of a range and a message text for Cyrillic only when the checkout's `.gatehouse.exs` sets `text: [cyrillic: :forbid]`; it SHALL refuse an `Approved-By:` line in a message text under any setting. Land, approve and the land queue SHALL pass their checkout to it. The mirror's `pre-receive` SHALL not judge a ref whose pushed tip sets `cyrillic:` to `:allow` or to a scoped list.

#### Scenario: no message is judged without forbid {#verification/FR-9190/S1}
- **GIVEN** a checkout with `text: [cyrillic: [code: :warn]]`, then one with `text: [cyrillic: :allow]`, and a commit whose message holds Cyrillic
- **WHEN** the range and a Cyrillic message text are judged
- **THEN** both pass, and a message text with an `Approved-By:` line is refused

#### Scenario: the mirror passes a tip that scopes the check {#verification/FR-9190/S2}
- **GIVEN** a mirror with the msgcheck hook and a pushed tip whose `.gatehouse.exs` holds `text: [cyrillic: [code: :warn]]`
- **WHEN** commits whose messages hold Cyrillic are pushed
- **THEN** the push is accepted

### Requirement: `verification/FR-9191` - the friction report lists each check's cost and real catches

`mix gatehouse.report --friction` SHALL not fail when the gates module declares no `steps/1`, and SHALL list each step refused in the last 14 days with its refusals, the minutes its red runs took, and its real catches: refusals whose head differs from the head of the step's next passing row by a change to a code path of `verification/FR-9189`.

#### Scenario: a code fix is a real catch, a fix of the check's own file is not {#verification/FR-9191/S1}
- **GIVEN** a catch ledger with a credo refusal 20 days ago, a credo refusal fixed by a change to `lib/a.ex`, and a ceilings refusal fixed by a change to `ops/ceiling.tsv`
- **WHEN** the friction report is built
- **THEN** credo shows 1 refusal, 1.5 minutes and 1 real catch, ceilings 1 refusal, 0.5 minutes and 0 real catches, and no passing step is listed

#### Scenario: a gates module without steps does not crash the report {#verification/FR-9191/S2}
- **GIVEN** `gates:` naming a module that defines no `steps/1`
- **WHEN** `mix gatehouse.report --friction` runs
- **THEN** it prints the report

### Requirement: `verification/FR-9192` - a check of the register's warn class never refuses

Each precommit and prepush step the register of this change classes `warn` SHALL carry `warns: :report` in `Ops.Gates`, so its findings print and are recorded in the catch ledger as `warned` and no date turns them into a refusal. The steps classed `block` SHALL keep their settings.

#### Scenario: warn-class steps are standing reports {#verification/FR-9192/S1}
- **GIVEN** `Ops.Gates`
- **WHEN** the steps of precommit and prepush are read
- **THEN** each step of the warn class has `warns: :report`
