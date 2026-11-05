## MODIFIED Requirements

### Requirement: `verification/FR-047` — a context's brief is printed from its declarations

`mix gatehouse.brief <Context>` SHALL print, for a context declared in
the contexts file that the `brief:` section of `.gatehouse.exs` names: its
layer, rank and allowed callees; its exports, read from the moduledoc tiers
of its modules (`platform/FR-144`); its Ash domains and each domain's
resources and their action names; every requirement id whose spec text
names one of its modules; a test command that runs the tests under its
paths; and every gate step whose scope covers its paths, with that step's
fix. Every fact SHALL be read from a declaration, a spec or the gate list at
run time; the task SHALL write no file. An unknown context SHALL print the
declared context names and exit non-zero. With `--json` it SHALL print the
same facts as one JSON object.

#### Scenario: a brief lists the context's resources and gates {#verification/FR-047/S1}
- **WHEN** `mix gatehouse.brief Hosting` runs in axonn
- **THEN** it prints the context's layer and rank, each of its resources with its actions, and the gate steps whose scope covers `apps/axonn/lib/axonn/hosting`

#### Scenario: a new resource appears with no doc edit {#verification/FR-047/S2}
- **WHEN** a resource is added to a context's domain and nothing else changes
- **THEN** the next brief for that context lists it

#### Scenario: an unknown context lists the known ones {#verification/FR-047/S3}
- **WHEN** the task is run with a name the contexts file does not declare
- **THEN** it prints the declared names and exits non-zero

#### Scenario: the brief prints as JSON {#verification/FR-047/S4}
- **WHEN** `mix gatehouse.brief Media --json` runs in Reelsberry
- **THEN** it prints one JSON object with the context's layer, exports, domains, requirements, test command and gates
