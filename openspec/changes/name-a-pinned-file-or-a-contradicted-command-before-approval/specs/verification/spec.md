## ADDED Requirements

### Requirement: `verification/FR-9122` - a draft that names a file an approved contract test pins must name that change

`mix gatehouse.openspec.graph_check CHANGE` SHALL read, at the base, every
test file that an approved or archived change's `contract.yaml` lists and
every file under a change's `contract/` directory, and SHALL take each
string literal in them that equals a tracked path as pinned by that test.
When the draft's `tasks.md`, its proposal's `## Impact` or its proposed
contract names a pinned path, the check SHALL report a blocking finding of
kind `pinned` naming the path, the test and its change, unless the draft
holds a MODIFIED requirement of that change or an `scr/` file that names
it, in which case the finding SHALL be advisory.

#### Scenario: a draft task on a pinned script blocks {#verification/FR-9122/S1}
- **GIVEN** an archived fixture change whose contract test reads `"scripts/release-smoke.sh"`, a tracked file, and a draft whose task 1.1 names `scripts/release-smoke.sh`
- **WHEN** the graph check runs on the draft
- **THEN** it reports one blocking `pinned` finding naming the script, the test and the archived change, and exits 1

#### Scenario: naming the change by an SCR clears the block {#verification/FR-9122/S2}
- **GIVEN** the same draft with an `scr/001-*.md` file that names the archived change
- **WHEN** the graph check runs
- **THEN** the `pinned` finding is advisory and the check exits 0

#### Scenario: a literal that is no tracked path pins nothing {#verification/FR-9122/S3}
- **GIVEN** a contract test whose only literal is `"deploy window"` and a draft whose task names `deploy window`
- **WHEN** the graph check runs
- **THEN** it reports no `pinned` finding

### Requirement: `verification/FR-1430` - the same command and flags with opposite outcomes, or one setting under two names, block a draft

The graph check SHALL read each scenario of the draft and of every
approved change for a backticked `mix TASK` call in its WHEN line and
class its THEN as `ok` (exit 0, prints, records, holds) or `refused`
(refuses, exits non-zero). When a draft scenario and a scenario of another
approved change name the same task with the same set of flag names and
different classes, it SHALL report a blocking `contradicts_flag` finding
naming both scenario ids, unless the draft holds a MODIFIED requirement
of the other or an `scr/` file naming it. A settings key the draft names
(a backticked word followed by a colon) that equals a key of the living
specs or an approved change after dropping a suffix `_s`, `_ms`,
`_minutes` or `_hours` SHALL give a blocking `setting_alias` finding
naming both keys.

#### Scenario: an unconditioned pause against a refusal blocks {#verification/FR-1430/S1}
- **GIVEN** an approved fixture scenario whose WHEN runs `mix lagrange.loop pause --by orchestrator --reason R` and whose THEN exits 2, and a draft scenario with the same call whose THEN holds the change
- **WHEN** the graph check runs on the draft
- **THEN** it reports a blocking `contradicts_flag` naming both scenario ids, and exits 1

#### Scenario: a different flag set is no contradiction {#verification/FR-1430/S2}
- **GIVEN** the same approved scenario and a draft scenario that runs `mix lagrange.loop pause --by orchestrator --reason R --for 2h` and holds
- **WHEN** the graph check runs
- **THEN** it reports no `contradicts_flag`

#### Scenario: one lapse under two names blocks {#verification/FR-1430/S3}
- **GIVEN** a living spec naming `claim_lapse_hours:` and a draft naming `claim_lapse:`
- **WHEN** the graph check runs on the draft
- **THEN** it reports a blocking `setting_alias` naming both keys
