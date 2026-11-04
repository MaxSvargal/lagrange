## Context

`gatehouse_openspec` grew on Lagrange's and axonn's trees, which share one
dialect. The first product whose tree differs (see proposal.md, Why) has
bare requirement ids, `x-` metadata keys, a `criterion:` test tag, its own
schema directory, and agent docs in another language. Each difference is a fixed pattern, not a new
idea, so each is a setting or a looser match.

## Decisions

- **Bare ids are read without a setting.** A heading title that starts with
  a string matching `@id_shape` is that requirement's id, in backticks or not.
  Alternative: an `id_quotes:` setting. Two forms of one id are not two
  dialects worth configuring, so it is rejected.
- **Metadata is a key map, not a parser hook.** `metadata: [status: "x-status"]`
  renames the key a check reads. Alternative: a callback module per product.
  A rename needs no code, so it is rejected.
- **Key tags are a list in `tests:`.** The tags live in `gatehouse`'s test
  reader, so the setting does too. Alternative: products rename their tags.
  A product's existing tests can be the oracle of its move and closed to
  edits, so it is rejected.
- **The schema link never deletes a directory.** When `openspec/schemas` is a
  directory, each shipped schema it lacks gets a link at
  `openspec/schemas/<name>`, and a schema the product holds is left alone.
  This is what the package README already promises; today the code raises.
- **An empty input is `warned`.** `stop-the-gates-reporting-green` makes a
  check that could not run fail. A check that ran over nothing is the same
  failure in a quieter form: it proves nothing and reads as `ok`. It is
  `warned`, not `failed`, because a new project can have no requirements yet.

## Reuse record

- `@id_shape` in `scenario_links.ex:16` already defines an id; `Ids` reuses it.
- `Gatehouse.OpenSpec.settings/1` already holds `openspec:`; `metadata:` joins it.
- The step outcomes of `stop-the-gates-reporting-green` (`ok`, `warned`,
  `failed`, `skipped`).

## Risks / Trade-offs

- **A bare id could match a heading that is not an id.** `@id_shape` needs
  `<capability>/FR-<n>`, which prose titles do not start with. A test holds
  one prose title that must not match.
- **`warned` on empty input changes today's output** for a product that points
  a check at an empty tree. That is the point: the run said `ok` and checked
  nothing.

## Enforcement

Each reading is in the check module that grades it (`Ids`, `Status`,
`ScenarioLinks`, `Gatehouse.Tests.SuiteChecks`, `Gatehouse.DocRules`), and
each check's step outcome comes from `stop-the-gates-reporting-green`'s
outcome type, so an empty read cannot print `ok`. A test per scenario
runs the check over a fixture tree in the other dialect.

## Resolved questions

- A ceiling row raised against the base ref is not failed by
  `bookkeeping`: `testing/FR-059/S5` keeps every raise unchecked, and the
  owner kept ceilings report-only (`give-every-ratchet-an-owner-and-an-end`
  adds only the expired or ownerless debt row as a failure). A product that
  wants raises made only by a person keeps that as its own step.
- A diff that touches protected paths is a generic step, specified in
  `grade-what-an-agent-changed` (`verification/FR-1003`), with a
  configurable base branch. This change does not add it.
