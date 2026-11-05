## 1. Removed packages

- [x] 1.1 Write `test/canary_removed_package_test.exs` first: a fixture Lagrange repository whose range deletes a package, and a fixture product that lists it. S1 is red on `main`, where the push proceeds. Then add the check to `Ops.Canary` and refuse in `mix prepush`'s canary step, also under `LAGRANGE_CANARY=0`. Verify `testing/FR-1026/S1`, `S2` and `S3`, and that `testing/FR-295/S1` and `S2` still pass. Oracle: matching the package name as text in `mix.exs` refuses S2 when a comment names the package, so S2's fixture product mentions it in a comment.
  Fault-injection: ops/lib/canary.ex -- replaced deps_in/1's AST walk with a line regex `{:(\w+),` over the mix.exs text
  Caught-by: ops/test/canary_removed_package_test.exs -- "a removed package no product names passes and is named as unused"
- [ ] 1.2 Run the check against local `main` and record its output in this task's note: it must refuse e99f3aa0 for axonn and Reelsberry. Verify by reading the output. Oracle: a check that reads the products at the range's head instead of their fetched `main` passes trivially.

## 2. Breaking entries

- [ ] 2.1 Write the Breaking report test first: a fixture range that changes a package's `lib` with no Breaking line, and a failing fixture product. It is red on `main`, where no entry is named. Then name the packages without a Breaking line in the canary's report. Verify `testing/FR-1027/S1` and `S2`. Oracle: counting any added CHANGELOG line, not only one under `### Breaking`, passes S2 and misses S1 when the range adds a line under `### Changes`, so S1's fixture adds one there.
- [ ] 2.2 Move the dangling `depends_on` entry of `packages/gatehouse_openspec/CHANGELOG.md` from "Changes" to "Breaking", saying that a product whose change names a dangling `depends_on` now fails `Status` (`verification/FR-1012`). Verify by reading the diff: the entry appears once, under `### Breaking` of `## Unreleased`, and `ops/test/changelog_merge_test.exs` passes.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate stop-a-push-that-breaks-a-product --strict`.
