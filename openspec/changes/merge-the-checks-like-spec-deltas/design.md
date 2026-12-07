## Context

See the proposal. Example of a check file for one RESHER requirement:
`resher@draft/243-checks-in-spec:openspec/changes/243-pilot-checks-in-spec-on-warehouses/checks/warehouses-and-bins/fr_003_check.exs`,
whose home after archive is `test/checks/warehouses-and-bins/fr_003_check.exs`.

## Decisions

### D1. The check is code in the declaration language, not a markdown table

A markdown table needs its own parser, cannot hold a property with
generators, and is checked only when tests run. A check module compiles at
`validate`, so a wrong field, an unknown outcome or an action the contract
does not name is refused before approval. Rejected: tables in `spec.md`.

### D2. Checks live in code and merge like spec deltas (owner, 2026-12-01)

Options weighed with the owner:

- A. Run checks from `openspec/specs/<capability>/checks/`: one place, but
  executable code in the documents folder, and runner, coverage, mutation
  and package ownership all reach into `openspec/`. Rejected by the owner.
- B. Promote on archive into a package test file (today, `testing/FR-080`):
  standard paths, but a copy, not a merge; files pile up per change and the
  next change finds the live test only through `promoted.tsv`.
- C. Home in code, delta in the change, merged on archive: chosen.
- D. The change edits live tests on its branch: the approved change folder
  would hold no expected values. Rejected.
- E. Code blocks inside `spec.md`: a markdown parser, no editor support.
  Rejected.

The unit of merge is the requirement, as in OpenSpec where a modified
requirement replaces the whole block, so archive replaces whole files and
never splices code. Protection from lane edits is not a goal: the owner
judged it unneeded; ordinary review covers it.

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

- Language: checks are code, so they are English in both repositories. A
  refusal is matched by its gettext msgid; a RESHER check that must match
  the Russian text reads it from the ru `msgstr` or from the scenario by id.
- A large table is long to read in review: a table may load its rows from a
  data file beside the check, merged with it.
- A home file edited between the cut and the archive: archive stops and
  names it; the change is refreshed, as for a spec delta conflict.
- A check that cannot compile before the code exists: it compiles against
  the contract's declared subjects, and runs red until the code lands.

## Open questions

None for the owner; the shape above follows the owner's decision of
2026-12-01.
