## Why

The proof of `main` excused real failures. `testing/FR-2080` excuses a test
file that was red on two trees whose diffs both miss it. The proof of `main`
compares `main` with itself, so its diff is empty and misses every file
(`packages/gatehouse/lib/gatehouse/tests/unrelated_reds.ex:83`). A file red on
two versions of `main` was therefore excused, and nothing ends an excuse.

MEASURED 2026-12-29 on the check host: 80 test files were excused, the first
on 2026-12-12. The proof of 1ba46234f printed 12 lanes as `quarantined`.
Three of the files were red since commit 1c73d85288 of 2026-12-13, which
changed the product templates and left the generator's recordings behind. The
repair of a red `main` (`coding-loop/FR-2230`) opened 67 items since
2026-12-21, and no item could name an excused file.

## What Changes

- **`testing/FR-2080`: an empty diff excuses nothing.** On a tree that is
  the base's own, every red file counts and none is recorded as unrelated.
  A lane keeps its excuse, and a red its base has too stays the base's
  finding.
- The `tree_guards` step prints its log from the first failure on. The gate
  summary cuts a long message, and until now it kept the compiler's lines
  and cut the failing test.

## Metric

`excused_test_files_on_main`: the test files a proof of `main` prints as
quarantined. 80 records on 2026-12-29, target 0 in the next proof.

## Impact

`packages/gatehouse` (`Gatehouse.Tests.UnrelatedReds`) and the `tree_guards`
step in `ops`. The next proof of `main` names more failures than the last,
because it stops hiding them. No product change.
