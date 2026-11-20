## ADDED Requirements

### Requirement: `verification/FR-1280` - a check declares itself and the gate lists derive from the registry

A check SHALL declare a stable id, a group, a default level, its inputs
(path globs, the compile graph, the diff or the whole repository), an
options schema under its own configuration key, whether its fix is safe,
unsafe or absent, and an explanation, and SHALL compute its findings from
the run context and its options alone. Each gate's steps, each step's
read or write class and the OpenSpec check list SHALL be derived from the
registered checks, so that a check registered once appears in every list
that selects its group. A renamed check id SHALL stay addressable through
a deprecation map that names its new id.

#### Scenario: one registration, every list {#verification/FR-1280/S1}
- **GIVEN** a fixture project whose registry holds a check in the `openspec` group with inputs `openspec/**` and no hand-written step for it
- **WHEN** the `precommit` table, the `openspec.check` list and `mix gatehouse.step <id>` are read
- **THEN** the check appears once in each, with the class its inputs imply, and `mix gatehouse.step` lists its findings one per row

#### Scenario: the two OpenSpec lists cannot diverge {#verification/FR-1280/S2}
- **GIVEN** a check added only to the registry's `openspec` group
- **WHEN** the OpenSpec checks a product runs and the steps of `mix openspec.check` are listed
- **THEN** both name the same checks in the same order

#### Scenario: an old id still answers {#verification/FR-1280/S3}
- **GIVEN** a ledger row and a `checks:` setting naming a check id that the deprecation map renames
- **WHEN** a gate runs
- **THEN** the row and the setting apply to the new id, and one advisory finding names the old id, the new id and the file to edit

### Requirement: `verification/FR-1281` - every finding has one shape and every output is built from it

Every check, adapter and wrapped step SHALL report findings of one shape:
rule id, level, file and line or region, message, a fingerprint that does
not change when unrelated lines move, a baseline state, suppressions and
an optional fix. The text, agent, JSON and SARIF 2.1.0 outputs of a gate
run SHALL be built from those findings, and none SHALL parse another
output's printed text.

#### Scenario: JSON comes from the findings {#verification/FR-1281/S1}
- **GIVEN** a fixture check whose finding message has no `file:line` prefix and contains a colon
- **WHEN** `mix gatehouse.run precommit --json` runs
- **THEN** the JSON finding carries the check's file, line, rule id and message exactly as the check returned them

#### Scenario: the fingerprint survives a moved line {#verification/FR-1281/S2}
- **GIVEN** a finding on a line, and the same file with three lines inserted above it
- **WHEN** the check runs on both trees
- **THEN** both findings carry the same fingerprint, and a change to the offending line itself changes it

#### Scenario: SARIF is valid {#verification/FR-1281/S3}
- **GIVEN** a gate run with one new, one baselined and one suppressed finding
- **WHEN** it writes SARIF
- **THEN** the file validates against the SARIF 2.1.0 schema and carries `baselineState` `new` and `unchanged` and one `suppressions` entry

### Requirement: `verification/FR-1282` - an exemption is a ledger row with a reason, an owner and an end

An allowance, exemption or skip of any check SHALL be a row of the one
ledger naming the check id, the path or fingerprint it covers, a reason,
an owner and an end date. A row that matches no finding SHALL fail its
check as stale, and a row past its end date SHALL fail it. A row without
an owner or an end SHALL fail as well.

#### Scenario: a stale exemption fails {#verification/FR-1282/S1}
- **GIVEN** a ledger exemption for a path that no longer produces the finding
- **WHEN** the check runs
- **THEN** it fails with one finding naming the row, its file and line, and the fix "drop the row"

#### Scenario: an expired exemption fails {#verification/FR-1282/S2}
- **GIVEN** an exemption whose end date is yesterday, and the finding it covers still present
- **WHEN** the check runs
- **THEN** the finding is reported as new and the row is named as expired with its owner

### Requirement: `verification/FR-1283` - a baseline only shrinks

A baseline SHALL hold existing findings keyed by check id, path and
fingerprint, and SHALL fall back to a per-path count when a check cannot
fingerprint. A finding the baseline holds SHALL be reported as unchanged
and SHALL NOT fail its step. A new finding SHALL fail it, and a baseline
entry no finding matches SHALL fail it as stale. A write SHALL only
remove or lower entries. A run under CI or the loop SHALL NOT create a
baseline or add to one.

#### Scenario: a new finding beside a baselined one {#verification/FR-1283/S1}
- **GIVEN** a baseline holding one finding of a check in a file, and a second, new finding of the same check in that file
- **WHEN** the check runs
- **THEN** the step fails naming only the new finding, and the baselined one is reported `unchanged`

#### Scenario: a fixed finding must leave the baseline {#verification/FR-1283/S2}
- **GIVEN** a baseline entry whose finding was fixed
- **WHEN** the check runs, and then `--write` runs
- **THEN** the run fails naming the stale entry, and the write removes it and adds nothing

#### Scenario: CI cannot grow a baseline {#verification/FR-1283/S3}
- **GIVEN** `CI=1` and a check with a new finding
- **WHEN** `--write` runs
- **THEN** it exits non-zero, names the finding and leaves the baseline file byte for byte

### Requirement: `verification/FR-1284` - a metric ceiling has one loader and one lowerer

Every ceiling over a measured number (bytes, lines, complexity, counts,
seconds) SHALL be read by one loader and lowered by one lowerer, which
apply the kind's headroom band and never raise a row. A raise SHALL take
the named decision that raises do today. A file under a ceiling kind that
the loader cannot read SHALL fail with its path and line.

#### Scenario: every ceiling kind lowers the same way {#verification/FR-1284/S1}
- **GIVEN** a fixture holding a test, complexity, bytes and role-options ceiling, each one unit above its measure plus band
- **WHEN** the lowerer runs once
- **THEN** each row is set to its measure plus its band, the owner and end tails are kept, and no other file changes

#### Scenario: a private parse is refused {#verification/FR-1284/S2}
- **GIVEN** a ceiling file with a row the loader cannot parse
- **WHEN** the check that reads it runs
- **THEN** it fails naming the file, the line and the expected row form

### Requirement: `verification/FR-1285` - one run context per gate run

A gate run SHALL compute the repository's file index, the base and the
changed files once, and every check SHALL read them from the run context.
A check's pass SHALL be reused only under a key over its declared inputs,
its options and the check's build. A check whose inputs are the compile
graph SHALL be keyed on that graph and not on the contents of the files
it reads. A key that a later full run contradicts SHALL be dropped and
recorded.

#### Scenario: one listing, one base {#verification/FR-1285/S1}
- **GIVEN** a fixture repository, a `git` that counts its calls, and five checks with path inputs
- **WHEN** one gate run runs them
- **THEN** `git ls-files` runs once, the base resolves once, and each check reports what it reports on `main`

#### Scenario: a cross-file check is keyed on the graph {#verification/FR-1285/S2}
- **GIVEN** a check with graph inputs that passed, and an edit to a module another module calls, with no edit to the caller
- **WHEN** the gate runs again
- **THEN** the check runs again, while a check whose path inputs did not change is reported as passed earlier

### Requirement: `verification/FR-1286` - a product configures and extends packs, never wraps them

Checks SHALL ship in packs: a platform pack, a pack per package and a
product's own pack. A product SHALL select packs and set each check's
level and options under the check's configuration key, and an unknown key
or an option the schema rejects SHALL be a finding naming the key. A
product's own check SHALL register and report like a platform check.

#### Scenario: a product option is validated {#verification/FR-1286/S1}
- **GIVEN** a product `.gatehouse.exs` setting an option the text check's schema does not declare
- **WHEN** any gate runs
- **THEN** one finding names the key, the check id and the options the schema accepts, and the run goes on

#### Scenario: a product check is a first-class check {#verification/FR-1286/S2}
- **GIVEN** a product pack with one check of its own
- **WHEN** the product's `precommit` runs and the check finds something
- **THEN** the finding is reported, baselined and emitted to SARIF exactly as a platform finding

### Requirement: `verification/FR-1287` - adapters bring outside rules in without rewriting them

A step wrapped by the legacy adapter SHALL run as it ran before and SHALL
report each failure as at least one finding carrying the step's name and
its fix. The Credo and Boundary adapters SHALL report each issue as a
finding with the tool's own check name as its rule id. An adapter whose
tool is absent SHALL say so in one advisory finding and SHALL NOT fail
the gate.

#### Scenario: every legacy step keeps its verdict {#verification/FR-1287/S1}
- **GIVEN** the Lagrange gate lists on `main`, each step wrapped by the legacy adapter
- **WHEN** `precommit` runs on a tree with one failing step and the same run happens on `main`
- **THEN** every step ends with the result it has on `main`, and the failing step reports at least one finding with its fix

#### Scenario: a Credo issue is a finding {#verification/FR-1287/S2}
- **GIVEN** a fixture file with one Credo issue
- **WHEN** the Credo adapter runs
- **THEN** one finding carries the Credo check's name as its rule id, with the file, line and message Credo printed

### Requirement: `verification/FR-1288` - every check is tested by the kit, and new checks start in the nursery

Every registered check SHALL have at least one valid and one invalid
case run by the shared check test kit, and a check with a fix SHALL have
a case whose fixed output is compared to a golden file. A registered
check without both cases SHALL fail the meta-check. A check in the
`nursery` group SHALL report findings and SHALL NOT fail a gate.

#### Scenario: a check without cases fails the meta-check {#verification/FR-1288/S1}
- **GIVEN** a registered check with an invalid case and no valid case
- **WHEN** the meta-check runs
- **THEN** it fails naming the check id and the missing case kind

#### Scenario: a nursery check never blocks {#verification/FR-1288/S2}
- **GIVEN** a nursery check that finds something
- **WHEN** `precommit` runs
- **THEN** the finding is printed with level `note`, and the gate exits 0

### Requirement: `verification/FR-1289` - hand-rolled gate mechanisms only decrease

A shrink-only ratchet SHALL count, per package, the gate mechanisms built
outside the kernel: private parsers of ledger or ceiling files, private
glob walkers, direct `git ls-files` or base diffs outside the run
context, steps without a registered check, steps that run a list of
commands as one opaque step, and finding shapes other than the one
finding. A count above its row SHALL fail and name each new site.

#### Scenario: a new private walker fails {#verification/FR-1289/S1}
- **GIVEN** the ratchet at its recorded counts and a diff adding a `defp wildcard` to a gate module
- **WHEN** `precommit` runs
- **THEN** the ratchet fails naming the file and line and the run-context function to use instead

#### Scenario: migrated sites lower the row {#verification/FR-1289/S2}
- **GIVEN** a diff that moves two private `git ls-files` calls onto the run context
- **WHEN** the gate passes and lowering runs
- **THEN** the row falls by two and no row rises

### Requirement: `verification/FR-1315` - a check's declaration owns every property the engine schedules it by

A registered check SHALL declare, in its own metadata, its id, its inputs (`verification/FR-1316`), its class (`:reads`, `:writes` or `:alone`), its slot, its memory budget in MB, its time budget in seconds, its level (`verification/FR-1317`), its ledger (`verification/FR-1320`), its fix and the ids it `needs`. The engine SHALL read these properties only from the declaration, and building the registry SHALL fail, naming the check and the field, when a check leaves a required field out or a project sets one of them in a table keyed by step name. A step SHALL start after exactly the steps its `needs` names, and its place in a list SHALL order nothing.

#### Scenario: one module is the whole step {#verification/FR-1315/S1}
- **GIVEN** a fixture pack with one new check whose metadata sets class `:writes`, slot `:compile`, memory 900 MB, budget 30 s and `needs: ["compile"]`, and no other file naming it
- **WHEN** `mix gatehouse.step <id> --explain` and `mix precommit` run
- **THEN** the explain output names each of those values, and the precommit table schedules the step after `compile` with class `:writes` and slot `:compile`

#### Scenario: a missing class fails at registry build {#verification/FR-1315/S2}
- **GIVEN** a fixture check whose metadata has no class
- **WHEN** any gate runs
- **THEN** it exits 1 before any step starts, naming the check id, the field `class` and the module file, and no step crashes mid-run

#### Scenario: list order is no edge {#verification/FR-1315/S3}
- **GIVEN** checks `a` and `b` listed in that order, `b` declaring no `needs`
- **WHEN** the gate plans the run
- **THEN** `b` may start before `a` ends, and a check declaring `needs: ["a"]` starts only after `a` ends

#### Scenario: a name-keyed table is refused {#verification/FR-1315/S4}
- **GIVEN** a gate module that still returns a class map or a memory baseline row keyed by a step name
- **WHEN** the registry is built
- **THEN** it fails naming the table, the step and the metadata field that replaces it

### Requirement: `verification/FR-1316` - one inputs declaration drives both the diff plan and the input key

A check SHALL declare its inputs as one keyword of `content:` globs, whose file contents enter its key, `paths:` globs, whose file paths alone enter it, `outside:`, a function or the built-in `:graph` naming state outside the checkout, and `whole_tree:`, a non-blank reason that the whole tree is its input. The same declaration SHALL decide whether a diff runs the check and what its pass is keyed on, and a named input set declared once in a pack SHALL be usable by several checks. A check that declares none of the four, or `whole_tree:` beside globs, or a blank reason, SHALL fail registry build naming the check.

#### Scenario: a diff outside the inputs skips the check {#verification/FR-1316/S1}
- **GIVEN** a check with `content: ["lib/**/*.ex"]` and a diff touching only `docs/a.md`
- **WHEN** `mix precommit` runs
- **THEN** the check's row reads `unaffected`, and with a diff touching `lib/a.ex` it runs

#### Scenario: a path-only input keys on the listing {#verification/FR-1316/S2}
- **GIVEN** a check that passed with `paths: ["openspec/changes/*/tasks.md"]`
- **WHEN** one such file's content changes and then a new such file is added
- **THEN** the first run reuses the pass and the second runs the check again

#### Scenario: a shared input set {#verification/FR-1316/S3}
- **GIVEN** a pack declaring the input set `package_code` once and two checks naming it
- **WHEN** both checks are explained
- **THEN** each lists the same globs, and an edit to the set changes both checks' keys

#### Scenario: no declaration fails {#verification/FR-1316/S4}
- **GIVEN** a check whose metadata declares no inputs
- **WHEN** the registry is built
- **THEN** it fails naming the check and the four input fields, and no baseline row can stand in for the declaration

### Requirement: `verification/FR-1317` - a skip and a report-only level carry an owner and an end

A check's level SHALL be `:block` or `:report`, and a report-level check SHALL print its findings and SHALL NOT fail the gate. A `skip:` entry or a `level: :report` setting that lowers a check below its declared level SHALL name a reason, an owner and an `until:` date, in the row shape of the ledger (`verification/FR-1282`). An entry with no owner or no end, or one whose end has passed, SHALL fail the gate naming the check, the entry's file and its owner. The gate table and `--explain` SHALL print each skip and lowered level with its reason, owner and end.

#### Scenario: a report-level check does not block {#verification/FR-1317/S1}
- **GIVEN** a check set to `level: :report` with owner and a future `until:`, and a finding
- **WHEN** `mix precommit` runs
- **THEN** the finding is printed, the gate exits 0, and the table row names the level, owner and end

#### Scenario: an expired skip fails {#verification/FR-1317/S2}
- **GIVEN** a `skip:` entry for a check whose `until:` was yesterday
- **WHEN** any gate runs
- **THEN** the gate fails naming the check, the entry and its owner, and the check runs

#### Scenario: a skip with no owner fails {#verification/FR-1317/S3}
- **GIVEN** a `skip:` entry with a reason and no owner
- **WHEN** any gate runs
- **THEN** it fails naming the entry and the missing `owner:`

### Requirement: `verification/FR-1318` - a check runs alone by its derived command and explains itself

Every step's command SHALL be derived as `mix gatehouse.step <id>` plus its declared arguments, and a step SHALL NOT carry a hand-written command text. `mix gatehouse.step` and `mix gatehouse.run` SHALL reject an unknown flag, naming it and the accepted flags, and exit 64. `mix gatehouse.step <id> --explain` SHALL print the check's guard and requirement ids, its inputs and current input key, class, slot, memory and time budgets, level, skip with owner and end, ledger file and row count, fix and source file, and SHALL run nothing.

#### Scenario: the fix line is runnable {#verification/FR-1318/S1}
- **GIVEN** a red check in a gate run
- **WHEN** the failure line's command is run as printed
- **THEN** it runs that check and its `needs` and exits 1 with the same findings

#### Scenario: a flag typo is refused {#verification/FR-1318/S2}
- **GIVEN** `mix gatehouse.step text --formt json`
- **WHEN** it runs
- **THEN** it exits 64 naming `--formt` and the accepted flags, and runs no check

#### Scenario: explain prints the declaration {#verification/FR-1318/S3}
- **GIVEN** a check with a ledger of 12 rows and a report level until a future date
- **WHEN** `mix gatehouse.step <id> --explain` runs
- **THEN** it prints every listed field, `12 rows`, the owner and end, and exits 0 with no step run

### Requirement: `verification/FR-1319` - a rung's plan shows why each step runs, skips or waits

`mix gatehouse.run <rung> --plan` SHALL print, for the current diff and without running a step, every step of the rung with its `needs` and one reason: `run`, `unaffected`, `cached <key>`, `skip: <reason>` or `waits on <ids>`. Its `--json` form SHALL hold the same rows. A plan SHALL name the same steps and reasons the run that follows it acts on, unless the tree changed between them.

#### Scenario: the plan names each reason {#verification/FR-1319/S1}
- **GIVEN** a fixture with one affected check, one unaffected, one cached pass, one skipped with an owner and one that needs the affected check
- **WHEN** `mix gatehouse.run precommit --plan` runs
- **THEN** it prints five rows with `run`, `unaffected`, `cached <key>`, `skip: <reason>` and `waits on <id>`, and no step's output

#### Scenario: the plan and the run agree {#verification/FR-1319/S2}
- **GIVEN** the fixture of S1
- **WHEN** `--plan --json` runs and then the gate runs
- **THEN** the steps the run started are exactly the plan's `run` and `waits on` rows

### Requirement: `verification/FR-1320` - a ratchet ledger and its merge rule are derived from the check that owns it

A check that ratchets SHALL declare its ledger in its metadata: kind, owner, band and a path that defaults to one derived from its id. The bookkeeping kinds, the ratchet and hint lists and the `.gitattributes` merge lines for ledgers SHALL be derived from these declarations, and `mix gatehouse.githooks` SHALL write the merge lines as one generated block marked as generated. A ledger file no check declares, or a generated block that differs from the declarations, SHALL fail the generated-files check naming the file and the command that rewrites it.

#### Scenario: a new ratchet takes one declaration {#verification/FR-1320/S1}
- **GIVEN** a fixture check declaring a `:ceiling` ledger with no path, and no other file naming it
- **WHEN** `mix gatehouse.githooks` runs and the check's row grows on a branch merged with one that lowers it
- **THEN** `.gitattributes` holds a generated line for the derived path with `merge=bookkeeping`, and the merge keeps the lower row

#### Scenario: an undeclared ledger fails {#verification/FR-1320/S2}
- **GIVEN** a `*.ceiling` file under the tree that no check declares
- **WHEN** the gate runs
- **THEN** it fails naming the file and that no check owns it

#### Scenario: a hand edit to the block fails {#verification/FR-1320/S3}
- **GIVEN** the generated block with one line removed by hand
- **WHEN** the gate runs
- **THEN** it fails naming `.gitattributes`, the missing line and `mix gatehouse.githooks` as the fix
