## ADDED Requirements

### Requirement: `verification/FR-906` — a diff gets one report

The review task SHALL produce one report for a diff, in which each finding names a file, a line, its claim and how it fails. The report SHALL list each source that ran and each that did not, with the reason. The report SHALL NOT fail the command because of a finding.

#### Scenario: a changed public function {#verification/FR-906/S1}
- **WHEN** a diff changes the arity of a published function that other packages call
- **THEN** the report names that function and each calling file

#### Scenario: nothing found and a source missing {#verification/FR-906/S2}
- **WHEN** no source finds anything and one source could not run
- **THEN** the report says so and names that source, and it does not call the diff clean

#### Scenario: a diff outside its change's scope {#verification/FR-906/S3}
- **WHEN** a diff under a named change alters a resource its contract does not declare
- **THEN** the report names that resource and that contract

### Requirement: `verification/FR-907` — the report shows which changes no test would catch

The report SHALL name each mutant of a changed clause that no test killed. A clause not mutated within the time budget SHALL be listed as unchecked.

#### Scenario: a surviving mutant {#verification/FR-907/S1}
- **WHEN** a changed clause has a mutant that every covering test passes
- **THEN** the report names the file, the line and the mutation

#### Scenario: the budget runs out {#verification/FR-907/S2}
- **WHEN** the budget ends before every changed clause is mutated
- **THEN** the report lists the remaining clauses as unchecked

### Requirement: `verification/FR-908` — a rule's yield is measured

The review task SHALL record for each rule how often a finding fired and how often it was gone by a later run. A rule with at least 20 firings of which fewer than half were acted on SHALL be listed for removal. A moved line SHALL count as the same finding.

#### Scenario: a finding acted on {#verification/FR-908/S1}
- **WHEN** a finding fires, and a later run on that branch no longer has it
- **THEN** the rule's acted-on count rises by one

#### Scenario: a rule people ignore {#verification/FR-908/S2}
- **WHEN** a rule has 20 firings and 5 acted on
- **THEN** the yield listing names that rule for removal, with both counts

### Requirement: `verification/FR-909` — the reviewer is measured against known defects

The benchmark SHALL run the review over recorded defects and clean commits, and SHALL report how many defects each source caught and how many findings it raised on clean commits. A lower catch count than the recorded baseline SHALL be reported as `warned`.

#### Scenario: a benchmark run {#verification/FR-909/S1}
- **WHEN** the benchmark runs over a corpus with a known defect a source can see
- **THEN** the output counts that defect as caught by that source

#### Scenario: a worse reviewer {#verification/FR-909/S2}
- **WHEN** a source is changed so that it misses a defect the baseline caught
- **THEN** the step reports `warned` and names the defect

### Requirement: `verification/FR-910` — an outside judge can only comment

A configured judge SHALL receive the diff's context as data and SHALL run without the caller's secrets. Its findings SHALL be comments. A finding citing a line outside the diff or its named callers SHALL be dropped and counted.

#### Scenario: a citation outside the diff {#verification/FR-910/S1}
- **WHEN** a judge returns a finding citing a file outside the diff and its callers
- **THEN** the report drops it and counts one dropped finding

#### Scenario: a judge that fails {#verification/FR-910/S2}
- **WHEN** the judge exits non-zero or returns invalid output
- **THEN** the report lists the judge as not run, and the review command still succeeds

#### Scenario: secrets {#verification/FR-910/S3}
- **WHEN** the caller's environment holds a variable not on the judge's allowlist
- **THEN** the judge's process does not see it
