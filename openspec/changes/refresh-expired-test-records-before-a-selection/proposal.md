## Why

A selection by function reads what the compiler recorded for each test file.
A record expires when a file it was compiled against changes, for example a
macro. A test file with no valid record is chosen by all its modules reach
(`testing/FR-12205`), and the only thing that gives it a new record is a run.
`Gatehouse.Tests.Affected` chose over the graph as it was
(`packages/gatehouse/lib/gatehouse/tests/affected.ex:423`), so on a checkout
that took other people's commits one small change ran test files it could not
affect.

MEASURED 2026-12-30 on this tree, on a Mac with 14 cores at load 55 to 75:

- 1,398 of 3,282 test files had no valid record, most of them expired.
- One function changed in each of 2,632 library files selected 1,523 test
  files on average, and 1,468 once every record held. In 385 of these
  changes the missing records cost 50 runs or more, in 165 at least 200.
- 44 library files without a record cost far more, 2,170 on average. The
  compile before a selection already renews 39 of them in 12 s, and the
  other 5 are fixtures.
- The keys of all test files took 39.2 s, because each test file walked the
  graph on its own.
- A gate dropped the pass of a test file whose run wrote its first record,
  as if the file had changed meanwhile.

## What Changes

- **`testing/FR-12278`: a selection refreshes the records it would widen
  for.** It predicts how many test files a record would leave out. From 50 on
  it loads them, runs none, and selects once more. A gate keeps the pass of a
  test file whose run gave it a record.
- **`testing/FR-12279`: one walk of the graph serves every test file.** The
  closures and the keys come from one pass over the strongly connected
  components. No key changes, so no test runs again for it.

## Metric

`test_files_with_an_expired_record`: the test files without a valid record
after a selection that loaded them. 1,398 before the load and 2 after it on
2026-12-30, both of them new files not yet in git.

## Impact

`packages/gatehouse`: `Gatehouse.CodeLinks`, its records, the closure, the
reach and `Gatehouse.Tests.Affected`. One new public function,
`Gatehouse.CodeLinks.load/3`. Every product that selects by function gets both
with the next version. No setting changes.
