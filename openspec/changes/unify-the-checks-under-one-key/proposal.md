## Why

The owner asked (chat, 2026-12-01) whether contract tests and the rest can
be one standard system, and what else stands out. Today one thing, the
check of a scenario, has many parallel mechanisms (counts on 2026-12-01):

- `contract.yaml` lists `scenarios: id -> test: file` by hand: 1388 rows in
  RESHER changes, and the same link is also written as `@tag scenario`.
- Contract tests under `contract/` are copied on archive into 18
  `test/promoted/` folders with a ledger, `openspec/promoted.tsv`
  (`testing/FR-080`).
- Two keys name a check: `@tag scenario` (1110 Lagrange files) and
  `@tag subject` (1061).
- Properties are written by hand with `ExUnitProperties` (87 Lagrange and
  68 RESHER files) instead of declared through
  `packages/lagrange_resource/test_kit/lagrange/test_kit/examples.ex:152`.
- A resource's `golden` examples
  (`packages/lagrange_resource/lib/lagrange/resource/verification.ex:160`)
  overlap the example tables of a companion.
- Twelve case modules in Lagrange (most used: `Lagrange.Platform.DataCase`
  278 files, `Lagrange.Loop.Case` 250) and four in RESHER each set up the
  platform in their own way.
- Plain ExUnit is the rule, not the escape: 1373 of 2142 Lagrange test
  files, 174 of 602 in RESHER.
- The scenario skeleton (`packages/gatehouse_openspec/lib/gatehouse/open_spec/scenario_skeleton.ex`)
  renders the lowest rung, an ExUnit module.

This change builds on two others. `merge-the-checks-like-spec-deltas`
gives the check home, the `Lagrange.Checks` DSL and the merge on archive
that this change makes the only one. `record-the-mounted-suites-tests`
makes the derived suites real test files, which is what lets them claim
scenario ids here.

## What Changes

- **One key.** A check is keyed by its scenario id. A subject key stays
  only where no scenario exists (a framework module's own behaviour) and
  is written by the same macro.
- **Contract tests are the change's checks.** `checks/` in a change
  replaces `contract/*_test.exs`; archive merges, never copies. Existing
  `test/promoted/` files move to their check homes, their ledger rows go,
  and `promoted.tsv` is retired when empty.
- **`contract.yaml` holds the interface only**: resources, actions,
  `requires`. The scenario-to-test map is computed by `validate` from the
  check modules and from the scenario ids derived suites claim; the
  `scenarios:` list is no longer written by hand.
- **One public entry.** `Lagrange.Checks` is the only DSL a check author
  writes; `Lagrange.Examples` and the invariants kit become its engine.
- **One case.** `Lagrange.Checks.case` carries tenant, actor, sandbox,
  fakes and clock for every rung; a product adds only its own setup through
  `product:`. The twelve Lagrange case modules and RESHER's four become thin
  aliases, then go.
- **Properties through the DSL.** A hand `ExUnitProperties` test becomes a
  declared `property` where it checks a scenario; the rest is counted as an
  escape.
- **Resource contracts stay, examples move.** `outcomes`, `requires`,
  `ensures`, `conserves` and `commutes` stay in the resource as code
  contracts checked on every call in test; `golden` examples move to
  checks.
- **One report.** Per scenario: rung, home and status, for both
  repositories, in the weekly report; the escape count only goes down.
- **A check is required only where a change writes.** `validate --strict`
  requires a check or a derived claim for each scenario a change adds or
  modifies; the scenarios of archived specs follow the migration below and
  never turn a run red on their own.
- **A check's home follows its subject.** The package of a check is the
  OTP application of the module its `subject:` names, so the home path
  needs no `app:` row in `contract.yaml`.
- **Old specs migrate on approval and in idle time** (owner, 2026-12-01):
  - On approval, `gatehouse.openspec.approve` lists the requirements the
    change adds or modifies whose tests are not yet checks, and appends one
    task per requirement to the change's `tasks.md` ("move the checks of
    FR-x to the ladder"). The approval commit still holds only the change
    folder.
  - In idle time, a generator writes one migration change per capability
    nobody touches, ordered by gain (test seconds, surviving mutants); the
    loops pick them when no product work is startable.
  - The mechanical part runs once, by tool, in one commit: the computed
    scenario map replaces the hand `scenarios:` lists, `test/promoted/`
    files move to their homes, and each "invariant for stream_data" line of
    a requirement gets a failing `property` stub.
  - The spec prose is never rewritten by the migration.
- **Migration by ratchet.** The gate refuses a new plain ExUnit test of a
  scenario without `escape:`; the escape count only goes down.
- **Recorded oracles are rows.** A table may draw its rows from recorded
  answers of an outside oracle (RESHER's 1C parity goldens, change 201),
  so a golden is a check row under the scenario id, not a second system.

## Consumers

- Lagrange: `packages/gatehouse_openspec/lib/gatehouse/open_spec/archived_scenarios.ex`,
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/promoted_pointers.ex`,
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/scenario_skeleton.ex`,
  `packages/lagrange_resource/test_kit/lagrange/test_kit/examples.ex`,
  `packages/lagrange_resource/lib/lagrange/resource/verification.ex`,
  `packages/lagrange_test_kit/lib/lagrange_test_kit.ex`.
- RESHER: its case modules and `contract.yaml` files, through change 241
  (kit cases directly) and pilot 243; its parity goldens (changes 91, 201,
  107-148) through the recorded-oracle rows.

Cost: one migration step per touched requirement; the computed map
replaces a hand list.
Escape hatch: `escape: "reason"` on a plain ExUnit check, counted.

## Impact

One concept, one key, one home, one DSL and one report for every check,
derived or written. Open drafts near this one, each with its place:

- `name-the-scenarios-each-kit-entry-proves`: folded in. Its `Proves`
  column is a view of the computed map (design D2), so the draft is not
  needed once the map exists.
- `keep-a-derived-example-apart-from-its-base-row`: a stability fix in the
  example engine; lands first, on its own.
- `ship-the-invariants-kit-with-the-test-kit`: lands before the
  "properties through the DSL" tasks, since the kit becomes the engine of
  `property` (design D7).
- `run-the-kits-check-in-the-gate`,
  `move-source-text-checks-from-tests-to-gate-rules` and
  `give-a-generated-app-its-verification-package`: separate, no order
  with this change; a generated app gets `Lagrange.Checks` like any other.

The 1C stand of
RESHER stays a separate oracle, queried when a scenario is written and in
the nightly differential run, never inside a lane's gate.
This changes the `contract.yaml` schema and the archive, so the person
approves it.
