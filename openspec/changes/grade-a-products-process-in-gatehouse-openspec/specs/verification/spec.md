## ADDED Requirements

Reason (`testing/FR-931`): a second product grades contracts today with its
own copy. These requirements let it drop that copy.

### Requirement: `verification/FR-991` — a product grades its own contract keys

The contract grader SHALL accept product keys on a resource, each named in
the product's settings with the DSL section path that holds it. One
generic reader SHALL take the actual value from that section through
`Spark.Dsl.Extension.get_opt/3` and `Spark.Dsl.Extension.get_entities/2`;
a declared `true` SHALL mean the resource uses an extension that defines
the section. The grader SHALL grade product keys as remaining work or
scope creep like the framework's keys. A key that no setting names and
that carries content SHALL still exit 3.

#### Scenario: a product key is remaining work {#verification/FR-991/S1}
- **WHEN** a contract declares `paper_trail: true` on a resource, the product's settings map `paper_trail` to the `[:paper_trail]` section, and the resource uses no extension that defines that section
- **THEN** the grader exits 1 and names `paper_trail` on that resource

#### Scenario: an unnamed key stays ungradable {#verification/FR-991/S2}
- **WHEN** a contract declares a key that no setting names
- **THEN** the grader exits 3 and names the key

### Requirement: `verification/FR-992` — creep is graded without a runner's snapshot

When a change has no `.baseline.json`, the grader SHALL take the baseline
from the derived snapshot at the base ref, read through git from each
capability's `openspec/specs/<cap>/contract.md` (`verification/FR-074`),
and SHALL grade scope creep against it.

#### Scenario: creep against the base ref {#verification/FR-992/S1}
- **WHEN** no `.baseline.json` exists and the DSL holds an attribute that neither the base ref's snapshot nor the contract declares
- **THEN** the grader exits 2 and names the attribute

### Requirement: `verification/FR-993` — remaining work passes the commit gate

With `--allow-remaining`, the grader SHALL exit 0 where it would exit 1,
SHALL print the remaining work, and SHALL exit 2 or 3 as without the flag.
A gate step that runs it so SHALL end `warned` when it printed remaining
work.

#### Scenario: an unfinished change commits {#verification/FR-993/S1}
- **WHEN** the grader runs with `--allow-remaining` on a change with remaining work and no creep
- **THEN** it prints the remaining work and exits 0, and the gate step running it ends `warned`

#### Scenario: creep still blocks {#verification/FR-993/S2}
- **WHEN** the grader runs with `--allow-remaining` on a change with scope creep
- **THEN** it exits 2
