## Context

See proposal.md, Why. `ScenarioLinks` already reads the living specs of
every `upstream:` root (`scenario_links.ex`, `held/3`, `upstream_ids/1`)
and their source definitions. A product's `upstream:` root is the
dependency's checkout, which `mix deps` keeps at the ref in `mix.lock`.

## Goals / Non-Goals

Goal: a product scenario met by the platform is counted as linked only
while a platform test at the pinned version still proves it. Non-goal:
running the platform's tests in the product.

## Decisions

### D1. A tab-separated map with two columns

Each row is `<product scenario id>\t<platform id>`. The platform id is a
scenario id or a requirement id, checked against `upstream_ids/1`
(`scenario_links.ex:291`), which already reads each upstream root's
living specs. Alternatives: a tag in the product's
spec (rejected: a product's specs may be closed to its agents, and the
link is bookkeeping, not a requirement); a list in `.gatehouse.exs`
(rejected: it grows with the product and belongs in a reviewed file).

### D2. The upstream root is the pin

The check reads the specs under the `upstream:` root. For a git
dependency that root is at the `mix.lock` ref, so a row needs no ref; a
bump that retires the platform id fails the gate on the bump commit,
which is when the product must decide. For a path dependency the row is
read against whatever the path holds, as `upstream:` already is.

### D3. The platform keeps its own scenarios tested

The product does not read the platform's test files. The platform's
`ScenarioLinks` already reports a held scenario that no test keys
(`scenario_links.ex:59`), and `testing/FR-943/S3` makes that fail the
platform's gate when the last keying test goes, so a scenario the pinned
platform holds is tested at that version. A requirement id is held when
the upstream specs hold the requirement.

### D4. A broken row fails, it is not a ceiling

A row that no longer holds is a wrong statement that a scenario is
proven, which grades correctness (`testing/FR-059`, last paragraph), so
it fails the step instead of being reported.

## Reuse record

- `ScenarioLinks` upstream reading (`upstream/2`, `upstream_ids/1`):
  reused for the platform's ids.
- The `unlinked:` baseline: unchanged; a mapped scenario must not also
  hold a baseline row (`baselined_linked` finding, reused).
- `Gatehouse.OpenSpec` settings: `coverage:` joins the section.
- `read-a-products-openspec-dialect`: needed so the product's own
  scenario ids are read at all.

## Enforcement

The map is read inside `Gatehouse.OpenSpec.ScenarioLinks.findings/1`,
which `mix openspec.check` and `precommit` already run, so a broken row
fails the same step that counts links. A test per scenario runs the check
over a fixture product root with a fixture upstream root.

## Risks / Trade-offs

- [A platform test that keeps its key but stops testing the behaviour] →
  the platform's own gate and mutation runs grade it; the product trusts
  the platform's test as it trusts the platform's code.
- [A row naming a platform scenario the platform holds in its own
  `unlinked:` baseline] → accepted: that baseline only shrinks, and the
  platform's gate fails a new unlinked scenario.
- [A bump fails on many rows at once] → each finding names its row, so the
  product sees exactly which proofs moved.

## Overlaps

Where a change already on `main` builds the same part, that change owns
it.

- `freeze-the-platform-foundations` (`testing/FR-943`) makes a row that
  points into another repository name a scenario id, not a path, and
  fails the platform's check when a scenario its specs hold is keyed by
  no test; that change owns the cross-repository key, so a coverage row
  names the platform scenario id and no test file.

## Deferred

Cut by the owner's simplification review (2026-11-05).

- **The test path column and the product-side test check.** Was the third
  column of D1, the test-file and key parts of `verification/FR-1006`,
  the old `verification/FR-1007/S1` (a bump that deletes the test) and
  `verification/FR-1007/S2` (a rekeyed test). Reason: `testing/FR-943/S3`
  already fails the platform's gate on an untested held scenario (D3).
  Build it when a product pins a platform whose gate does not run that
  check.

## Open Questions

None.
