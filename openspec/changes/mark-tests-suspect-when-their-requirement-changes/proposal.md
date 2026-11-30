## Why

A scenario's text can change while the test that grades it does not, and
nothing says so. The obligation lock moves the scenario's row
(`verification/FR-072`), the link check is satisfied because the test
still names the id (`testing/FR-016`), and the test stays green against
the old text.

MEASURED 2026-12-01 over the 30 days to `c612414313`, by reading
`git log` of `openspec/specs/obligations.lock` and the test links at the
head (scenario tags, subject keys and `# protects:` lines; method in
design Evidence; no test was run):

- 108 non-merge commits touched the lock; 23 of them changed the digest of
  41 scenario rows; 27 of those rows had a linked test, and in 24 the
  commit that moved the row touched none of its tests.
- Counting each row's last move against the last commit of its tests, 6
  rows moved after the last commit of every linked test, for example
  `testing/FR-1035/S1` (moved in `ccf48a8eb6`, 2026-11-19;
  `packages/gatehouse_openspec/test/claude_plugin/contract_guard_test.exs`
  last changed earlier) and `engine/FR-557/S1` (`0f17a15902`;
  `packages/lagrange_engine/test/lagrange/engine/flow/run_subject_test.exs`).
- Not every such row is stale: `deployment/FR-093/S3` changed its WHEN and
  THEN in the archive commit `af0426f4f9` (2026-11-14), while
  `packages/lagrange_host/test/host_wide_names_test.exs` was rewritten
  for the new text a day earlier (`b4def889b0`) against the change's
  delta. A rule that compares only the living spec would flag it; the rule
  here also reads the open deltas of the test's own commit.

No reviewer can see a stale test in a diff that does not touch it. The
links already exist; what is missing is comparing their ages.

## What Changes

- **Suspect tests (`verification/FR-9109`).** A test is suspect for a
  scenario when the scenario's lock digest today matches none of the
  digests the scenario had, in the living spec or an open change's delta,
  in the commit that last changed the test. Links are the ones already
  written: scenario and subject keys and `# protects:` / `# guards:` lines.
  No new annotation. `mix gatehouse.openspec.suspects [--since REF]` lists
  them.
- **Re-confirm on the diff that moves a scenario
  (`verification/FR-9110`).** A branch diff that moves a scenario's lock
  row fails while a linked test is suspect, until the diff changes the test
  or records `confirmed: <scenario> <reason>` with
  `mix gatehouse.openspec.confirm`, a row keyed by the scenario's current
  digest, so the confirmation expires when the text moves again.

## Overlap with other changes

- `testing/FR-016` and `Gatehouse.OpenSpec.ScenarioLinks` (living): which
  tests link a scenario; reused as is.
- `verification/FR-072` and `Gatehouse.OpenSpec.ObligationLock` (living):
  the digests; reused as is, including `spec_rows/2` for a change's delta.
- `select-tests-for-data-files-and-alarm-a-red-proof` (approved,
  `testing/FR-1434`): reads `# guards:` and `# protects:` headers for
  selection; this change reads the same headers for links and shares the
  parser once both land.
- `derive-a-products-tests-from-its-declarations` (draft,
  `verification/FR-1236`): a derived test key leaves only with its lock
  row; it is about generated keys, not a hand-written test's age.
- `keep-each-scenarios-latest-result-across-runs` (approved): a scenario's
  latest result, not whether its test was written for its current text.
- `verification/FR-1188` (living): a modified guard requirement needs a
  person; orthogonal.

## Non-Goals

- Judging whether a test still asserts the new text. A touch or a reasoned
  confirmation is the evidence; the reviewer reads it.
- Failing on suspects the history already holds: the six of today are
  listed by `mix gatehouse.openspec.suspects` and cleared by their
  owners;
  only a diff that moves a scenario fails.
- Requirement-level digests: only scenario rows make a test suspect,
  except through a `# protects:` line naming the requirement, which links
  each of its scenarios.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-9109` and `verification/FR-9110`.

## Impact

- `gatehouse_openspec`: a new `Gatehouse.OpenSpec.Suspects` check, `mix
  gatehouse.openspec.suspects` and `mix gatehouse.openspec.confirm`; a
  `confirmed:` setting; `openspec/confirmed.tsv` (new, `merge=union`).
- The orchestrator skill's `references/tools.md`: two rows.
- Products on the `lagrange` schema get the same check.

## Metric

Scenario rows that moved after every linked test: 6 at `c612414313`
(before the delta rule of `verification/FR-9109/S2` clears some).
Target: no diff adds one (the check), and the count falls to 0 within two
weeks of task 2.1 landing.
