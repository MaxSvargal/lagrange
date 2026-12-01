## Context

See the proposal. Example of a check file for one RESHER requirement:
`resher@243-pilot-checks-in-spec-on-warehouses:openspec/changes/243-pilot-checks-in-spec-on-warehouses/checks/warehouses-and-bins/fr_003_check.exs`.

## Decisions

### D1. The check is code in the declaration language, not a markdown table

A markdown table needs its own parser, cannot hold a property with
generators, and is checked only when tests run. A check module compiles at
`validate`, so a wrong field, an unknown outcome or an action the contract
does not name is refused before approval. Rejected: tables in `spec.md`.

### D2. The check stays under `openspec/specs/`, it is not moved into code

Moving the file into a package (today's promotion) makes it an ordinary
test that a lane may edit together with the code it grades. Keeping it on
the read-only path keeps the oracle held by the approval. Rejected:
promotion for new changes. Cost: fixing a wrong check needs a change; an
errata change of checks only is the fast path.

### D3. A check names contract subjects, not internals

A check may name the resources, actions and fields `contract.yaml`
declares. A rename inside the code does not touch the spec; a rename of a
contract subject already takes a change.

### D4. One prose, one check, no glue layer

Gherkin keeps prose and step definitions apart, and the glue drifts. Here
the scenario prose is for people and the check is complete on its own; the
only link is the scenario id.

### D5. Derived suites claim scenarios explicitly

A derived suite lists the scenario ids it covers, so `validate` can tell a
covered scenario from a forgotten one, and nobody writes a check the
platform already derives.

### D6. Rungs are counted, escapes ratchet

Each check declares its rung by its macro. The report counts them; the
escape count may only go down, raised only by a change.

## Risks

- Cyrillic in RESHER checks: allowed, `openspec/` is the spec exception of
  the RESHER language rule; Lagrange checks stay English.
- A large table is long to read in review: a table may load its rows from a
  data file in the same `checks/` folder, under the same approval.
- A check that cannot compile before the code exists: it compiles against
  the contract's declared subjects, and runs red until the code lands.

## Open questions

None for the owner; the shape above follows the owner's decision of
2026-12-01.
