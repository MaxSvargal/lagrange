## MODIFIED Requirements

### Requirement: `testing/FR-059` — a ceiling or baseline overflow is reported and never fails a gate

Every `*.ceiling` file and every `ops/baselines/*.tsv` file, with
`surface.baseline` and the byte and unenforced ceilings of the agent docs,
holds a measured number. When a measure is over its row or has no row,
`precommit`, `prepush` and `mix openspec.check` SHALL print it as a
finding, SHALL end that step `warned`, and SHALL NOT fail the gate for it,
except for a hot doc the diff touched (`verification/FR-1094`). A step
SHALL count only the findings its diff is answerable for
(`verification/FR-1092`). A reviewer reads the findings
and decides; a gate SHALL NOT block on a ceiling. The rows SHALL keep
recording the measure and SHALL fall when a gate writes them, as their
band allows (`verification/FR-1090`). A new row SHALL need no annotation,
and a raised limit row SHALL name the change that decided it
(`verification/FR-1093`); no trailer and no count of raising commits SHALL
be checked.

A check that grades correctness SHALL keep failing: compile, format, credo,
tests, OpenSpec structure, telemetry declarations, the tier table, source
reads, framework subjects, forbidden domain edges, uncited or dangling doc
rules. A debt row past its end date or without an owner (`testing/FR-929`)
SHALL fail too: its date is a person's commitment, not a measure.

#### Scenario: an app's counts over their rows are reported {#testing/FR-059/S1}
- **GIVEN** an app whose `slow` and `support_lines` rows are below their measured counts, and a diff that touches that app's tests
- **WHEN** the product tests are checked
- **THEN** both findings are marked reported, the step ends `warned` without failing the gate, and the report names each count and row

#### Scenario: a package's counts over their rows are reported {#testing/FR-059/S2}
- **GIVEN** a package whose `lines` row is below its measured test lines, and a diff that touches that package's tests
- **WHEN** the package tests are checked
- **THEN** the finding is marked reported, and the step ends `warned` without failing the gate

#### Scenario: a rule still fails {#testing/FR-059/S3}
- **GIVEN** a doc rule with no citation and an `(unenforced)` count over its ceiling
- **WHEN** `docs.rules` runs
- **THEN** the uncited rule is an error and the count is a printed note

#### Scenario: a domain edge over its baseline is reported {#testing/FR-059/S4}
- **GIVEN** an edge whose measured count is above its baseline row
- **WHEN** the domain graph is checked
- **THEN** the verdict is `warned` and the report names the edge as reported, not failing

#### Scenario: a raised value needs no reason {#testing/FR-059/S5}
- **WHEN** `mix openspec.check` lists its checks
- **THEN** neither "ratchet raises explained" nor "ratchet raise counts" is among them, and no `Ratchet-Raise:` trailer is read anywhere

#### Scenario: an expired debt row still fails {#testing/FR-059/S6}
- **GIVEN** a debt row whose end date has passed and a limit row below its measured count
- **WHEN** the gate runs
- **THEN** the debt row fails the step, and the limit row is only reported

#### Scenario: someone else's overrun is not this diff's finding {#testing/FR-059/S7}
- **GIVEN** a package whose `lines` row is below its measured test lines, and a diff that touches none of that package's files
- **WHEN** the package tests are checked
- **THEN** the step ends `ok` and prints nothing about that row

### Requirement: `testing/FR-053` — every test tree is held to one hygiene rule set whose existing hits only fall

The patterns a test uses in place of a kit helper SHALL be declared in one
rule set. Each rule SHALL name:
- its matcher;
- the trees it reads;
- the helper that replaces it;
- its anchor in the testing-practices doc;
- the change that introduced it.

The rule set SHALL read every app, package and SDK test tree and the app
kits' trees. Its rule for direct wall-clock reads SHALL read only the `lib`
trees declared as having a clock port.

The `source_rules` step SHALL fail on a hit on a line the diff adds. The
failure SHALL name the file, the line, the rule, the replacing helper and
the practices-doc anchor.

A hit already in a tree SHALL count toward that tree's row for the rule.
A writer SHALL only lower that row, and a count over it SHALL be reported
as `testing/FR-059` says, never failing the step.

A site whose subject is the pattern itself SHALL be a permitted entry with
a reason. A permitted entry that no longer matches SHALL be reported.

A rule another requirement already refuses SHALL be declared once, in this
set, and SHALL keep that requirement's refusal.

#### Scenario: one table names every rule and its replacement {#testing/FR-053/S1}
- **WHEN** the rule set is listed
- **THEN** it holds `sleep`, `polls`, `put_env`, `os_env`, `process_internals`, `wall_clock`, `internet_host` and `support_require`, each with its trees, replacing helper, practices anchor and introducing change, and no other gate step defines any of them

#### Scenario: a new hit in a package test is refused with its replacement {#testing/FR-053/S2}
- **GIVEN** a diff that adds `:sys.get_state(pid)` to a test file under `packages/lagrange_engine/test`
- **WHEN** the `source_rules` step runs
- **THEN** it fails naming the file and line, `process_internals`, the public message or event to assert instead, and the practices-doc anchor

#### Scenario: an existing hit is counted, not refused {#testing/FR-053/S3}
- **GIVEN** a test file holding an `Application.put_env` line the diff does not touch, and a tree whose `hygiene_put_env` row equals its count
- **WHEN** the `source_rules` step runs
- **THEN** it passes

#### Scenario: the ceiling only falls {#testing/FR-053/S4}
- **GIVEN** a diff that removes three `Code.require_file` lines of test support from one app, and another tree whose `hygiene_put_env` count is one over its row
- **WHEN** `mix fix` runs and then the `source_rules` step runs
- **THEN** the app's `hygiene_support_require` row falls by three, the other tree's count is reported without failing the step, and no trailer is read

#### Scenario: an SDK tree is read {#testing/FR-053/S5}
- **GIVEN** a diff that adds `Process.sleep(10)` to a test under `packages/lagrange_gen/test`
- **WHEN** the `source_rules` step runs
- **THEN** it fails naming `sleep` and the event assertion to use

#### Scenario: a clock read is refused only where a clock port is declared {#testing/FR-053/S6}
- **GIVEN** a diff that adds `DateTime.utc_now()` to a module under `packages/lagrange_engine/lib`, and another that adds it to a `lib` module in no declared clock tree
- **WHEN** the `source_rules` step runs
- **THEN** the first is refused naming the engine clock's function, and the second is not reported

#### Scenario: a public host needs the reference tier {#testing/FR-053/S7}
- **GIVEN** a diff that adds a request to `https://api.github.com` in a test without the `:integration_reference` tag, a request to `http://127.0.0.1:4001` in another, and the same public host in a test tagged `:integration_reference`
- **WHEN** the `source_rules` step runs
- **THEN** only the first is refused, naming the loopback listener or stub transport to use

#### Scenario: a stale permitted site is reported {#testing/FR-053/S8}
- **GIVEN** a permitted entry for a file that no longer matches its rule
- **WHEN** the `source_rules` step runs
- **THEN** it fails naming the entry and saying to drop it
