## Context

A lane that fails is rerun test by test (`lagrange@705650d01:packages/gatehouse/lib/gatehouse/tests/lanes.ex:1152`). The
verdict is "passes alone" when every rerun exits 0 and "fails alone" at the first non-zero exit.

## Evidence

All MEASURED 2026-11-28 from `~/lanes/rsflaky154-1128.md` (read only), RESHER branch `lane/rsflaky154-1128`:

1. Run 2 (`c08dd11e`) exit 0 with "passes alone 3 times, failed under load: ...everywhere_test.exs:10 / :14".
2. Run 3 (`525401c6`, each generated test on its own line) printed six "fails alone" tests, each failing alone on
   rerun 1 of 3. The same tests failed in run 2; the rerun of the shared line ran none of them.
3. The cause of the six failures was in the tests, not load (the report's per-test causes).

## Decisions

### D1. The rerun is read for the tests it ran (`testing/FR-1612`)

The rerun runs with `--trace` appended, and its output is read for the "test NAME" lines. The rerun counts when each
failed test's name is among them, or the count and the names equal the failed set. The failed test's name is read from
the first log next to its location.

### D2. Not rerun is red (`testing/FR-1613`)

A rerun that ran 0 tests or other names ends in `{:not_rerun, ran}`. The lane stays failed, and the line reads
"not rerun: LOCATION ran 0 of 6 failed tests (ran: NAMES)". It is not an environment result and not a flake entry.
Rejected: rerunning the whole file, which costs the file's wall and is wrong for a failure of one test.

## Risks / Trade-offs

- `--trace` runs the rerun serially (`--max-cases 1`); the rerun is one test, so the cost is small.
- A test name that repeats in a file (a generated name) is matched by count as well as name.
