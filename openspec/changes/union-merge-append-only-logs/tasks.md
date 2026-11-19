## 1. The check

- [x] 1.1 Write `verification/FR-1292/S1` and `S2` first in `packages/gatehouse/test/gatehouse/append_only_attributes_test.exs` with a temporary repository; both red on the base, which has no such check. Then add `Gatehouse.AppendOnly.Attributes` and the `append_only:` setting (design D1, D2). Verify S1 and S2. Oracle: a check that accepts any non-empty `merge` value passes S1 and fails S2.
  Verified: S1 and S2 red on the base (no `Gatehouse.AppendOnly.Attributes`), then green with `bookkeeping/attributes_test.exs` (4 passed). S2 runs the check on a log set to `text`, `binary`, `bookkeeping` and `union`, merges two appending branches for each value the check passes, and asserts only `union` passed. A root that declares nothing or is not a git checkout gives no finding.
  Fault-injection: `not_union/2` rejects every value but `unspecified` and `unset`, so any set `merge` value passes.
  Caught-by: `verification/FR-1292/S2` (`merge=text passed the check but the merge stopped`) and S1's `merge=bookkeeping` assertion.

## 2. The generated product

- [x] 2.1 After 1.1, declare `docs/agents/measurements.md` and `openspec/lessons.tsv` in `packages/lagrange_gen/priv/base/.gatehouse.exs`, write their `merge=union` lines into the generated `.gitattributes`, and add the check to both ladders. Verify `mix lagrange.gen` output for a fresh product passes `mix precommit`, and removing a line makes it fail.
  Verified: there is no `mix lagrange.gen`; the base template `mix lagrange_gen.new` writes (`LagrangeGen.Base.files/3`) now holds `.gitattributes` and the declaration. `generated_app_append_only_test.exs` writes that tree with both logs into a git repository: the check gives no finding, and with the `openspec/lessons.tsv` line removed it names that file and line. Both ladders run `{:append_only, Gatehouse.AppendOnly.Attributes}` (asserted there and in `verification/FR-066/S2`); the eight golden files recorded the two changed files. A full `mix precommit` inside a freshly generated product was not run: it fetches hex deps; the check step is what this task adds to it.
  Fault-injection: drop the `openspec/lessons.tsv merge=union` line from `priv/base/.gitattributes`.
  Caught-by: `generated_app_append_only_test.exs` ("a generated product's declared logs pass the check, and a removed line fails it").

## 3. Gates

- [x] 3.1 Run `mix precommit` and `openspec validate union-merge-append-only-logs --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
  Verified: `mix precommit` green on base main at `beff6402e`, tree `4e3a9e1227fc` (the tree of 1.1 and 2.1); `openspec validate union-merge-append-only-logs --strict` reports the change valid.
