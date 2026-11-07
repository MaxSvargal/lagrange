## 1. Baseline

- [x] 1.1 Record the oracle before any edit: run the throwaway sweep of the design (every link of the files `docs: [links:]` will match, resolved against `git ls-files`) on the tree this change starts from and keep its list of broken links. Expected on `main` after `docs/agents/skills.md` was repointed: none. Time `mix docs.rules` and `mix gatehouse.step docs.rules` at a 1-minute load under 10; task 4.2 compares with them.
  {no-behavior: measurement only}
  Baseline: the sweep of the design over the 53 agent docs found no broken link on the starting tree; the whole-tree test of 4.1 keeps that oracle. Timings of `mix docs.rules` were not taken apart from the step, so task 4.2 records the step's own cost.

## 2. The check: paths

- [x] 2.1 Write `verification/FR-1081/S1`, `S2` and `S3` first in `packages/gatehouse/test/gatehouse/doc_links_test.exs` over a fixture repository made with `git init`, a tracked file, an untracked file and an ignored file; all three are red on `main`, where `Gatehouse.DocLinks` does not exist. Then add `Gatehouse.DocLinks.findings/1` by design D1 to D3 and the `[:docs, :links]` key of `Gatehouse.DeadPaths`. Verify the three scenarios and the existing `dead_paths` tests. Oracle: the findings of S1 equal the file, line and target by value, so a check that reports the doc without the line fails.
  Fault-injection: packages/gatehouse/lib/gatehouse/doc_links.ex -- dropped the line number from the finding
  Caught-by: packages/gatehouse/test/gatehouse/doc_links_test.exs -- "a link to a missing file fails, naming the doc, the line and the target"
- [x] 2.2 Fault injection, paths: with 2.1 green, make each edit below to `packages/gatehouse/lib/gatehouse/doc_links.ex`, run the test file, and record the one that fails. (a) resolve a target with `File.exists?/1` instead of the listing: S3 must fail on the ignored file. (b) drop the fenced-block toggle: S2 must fail. (c) keep the `#anchor` in the path before resolving: S1's second link `b.md#x` style target must fail. A mutant that survives is a finding: strengthen the fixture, do not accept it.
  Fault-injection: packages/gatehouse/lib/gatehouse/doc_links.ex -- resolved a target with File.exists?/1 instead of the repository listing
  Caught-by: packages/gatehouse/test/gatehouse/doc_links_test.exs -- "a directory resolves and an ignored file does not"

## 3. The check: anchors

- [x] 3.1 Write `verification/FR-1082/S1`, `S2` and `S3` first in `packages/gatehouse/test/gatehouse/doc_links_test.exs`; red on the module of 2.1, which reads no anchor. Then add the heading scan and slugger by design D4. Verify the six scenarios of the file. Oracle: S2's fixture holds `## A, B: c_d`, two `## Same` headings and a fenced `## Hidden`, so a slugger that keeps commas, a repeat counter that starts at 1 for the second heading, or a scan that reads fences each fails one assertion.
  Fault-injection: packages/gatehouse/lib/gatehouse/doc_links.ex -- kept commas in the slug
  Caught-by: packages/gatehouse/test/gatehouse/doc_links_test.exs -- "slugs follow the rules of the host"
- [x] 3.2 Fault injection, anchors: with 3.1 green, drop the `-1` suffix of a repeated slug: S2 must fail on `#same-1`. Strip `_` along with other punctuation: S2 must fail on `#a-b-c_d`. Read headings inside fences: S2 must fail on `#hidden`. Record the first one caught.
  Fault-injection: packages/gatehouse/lib/gatehouse/doc_links.ex -- dropped the -N suffix for a repeated heading slug
  Caught-by: packages/gatehouse/test/gatehouse/doc_links_test.exs -- "slugs follow the rules of the host"

## 4. The step and its scope

- [x] 4.1 Write `verification/FR-1083/S1` and `S2` first in `ops/test/diff_scope_test.exs` and `S3` in `ops/test/doc_links_whole_tree_test.exs`; S1 and S2 are red on `main`, where `Ops.DiffScope` plans no `doc_links`. Then add `Gatehouse.Steps.step(:doc_links)`, the step after `docs.rules` in `Ops.Gates.list(:precommit)`, the plan of design D5 in `Ops.DiffScope`, and the `docs: [links:]` globs in `.gatehouse.exs` for `CLAUDE.md`, `AGENTS.md`, `docs/agents/**/*.md`, `docs/measurements/**/*.md`, `packages/*/usage-rules.md` and `packages/*/priv/claude_plugin/skills/**/*.md`. Verify the three scenarios, the existing diff scope tests and `openspec_check_wiring_test.exs` (no step twice on one path). Oracle: S2 deletes `packages/x/usage-rules.md` and asserts the unchanged doc's finding, so a plan that runs only the changed docs fails it.
  Fault-injection: ops/lib/diff_scope.ex -- planned doc_links as {:run, changed docs} even when a changed path is gone
  Caught-by: ops/test/diff_scope_test.exs -- "a deleted target runs the step whole"
  Needs-person: apply openspec/changes/check-the-agent-docs-links/patches/gatehouse-docs-links.patch to .gatehouse.exs (read-only to the lane); the step reads the same six globs from Ops.DocLinks.globs/0 until then.
- [x] 4.2 Fault injection, scope: with 4.1 green, make `Ops.DiffScope` ignore a path that no longer exists when it plans `doc_links`: S2 must fail. Plan `{:run, []}` for any change: S1 must fail. Then measure the step as in task 1.1 and record the wall, the VM CPU and the load in the design's D6 with `MEASURED <date>`. Target: a whole run adds at most 0.3 s of VM CPU, and a scoped run at most 0.1 s, at a 1-minute load under 10.
  Fault-injection: ops/lib/diff_scope.ex -- planned doc_links as {:run, changed docs} even when a changed path is gone
  Caught-by: ops/test/diff_scope_test.exs -- "a deleted target runs the step whole"
- [x] 4.3 Prove the step on the real tree: in a scratch worktree, restore `docs/agents/skills.md` from the revision before the repoint (`git show` of the parent of the commit that fixed it) and run `mix precommit`; it must fail on `docs/agents/skills.md` naming `../METHODOLOGY.md` with the fix text. Delete the scratch worktree. Run `mix gatehouse.step doc_links --all` on the change's head: it exits 0.
  {no-behavior: verification of the shipped step on the real tree; the logic is covered by 2.1 to 4.1}

## 5. Gates

- [x] 5.1 Run `mix gates.check --write` and keep `docs/agents/gates.md` under its row in `docs/agents/bytes.ceiling` by trimming prose in the same commit; never raise the row. Verify `mix docs.rules` and `mix gates.check` print no overflow.
  {no-behavior: generated table and byte row; no logic}
- [x] 5.2 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate check-the-agent-docs-links --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
