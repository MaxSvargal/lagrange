## 1. Remap line citations

- [x] 1.1 Write a test first in `packages/gatehouse_openspec/test/`. Use a repository whose change cites `lib/a.ex:10`, then a commit that adds three lines above line 10 and one that edits line 10 of a second cited file. `--remap --write` turns the first citation into `lib/a.ex:13` and prints the second as needing a reader, unchanged. Then write the task on `Gatehouse.OpenSpec.Citations`'s citation pattern and add it to `mix fix`. Verify `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test`. {tokens: 60000}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test` (the six tests of `test/mix/tasks/gatehouse_openspec_citations_test.exs` green; `claude_plugin_stop_test.exs:112` fails on the base too). The diff runs from the document's last commit to the working tree, which is `HEAD` on a clean tree, so `mix fix` also shifts citations past a lane's uncommitted moves; a document with uncommitted edits is left and printed, so a second run shifts nothing twice.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/citations.ex -- `before?/2` takes a hunk ending on the first cited line as before it
  Caught-by: packages/gatehouse_openspec/test/mix/tasks/gatehouse_openspec_citations_test.exs:50 -- "--write shifts a citation outside every hunk and leaves one inside" (`lib/b.ex:10` is not printed as needing a reader)
- [x] 1.2 Run `mix gatehouse.openspec.citations --remap --write` on the tree. Commit the shifted citations with the task. A citation printed as needing a reader goes into the hand-back, not into an edit. Verify `mix gatehouse.step proposal_checks` passes. {tokens: 30000}
  Verify: `mix gatehouse.step proposal_checks` passed. 950 citations shifted in 370 documents, only digits changed; 337 printed as needing a reader and 217 left on an unresolved or missing path, listed in the hand-back.
  Fault-injection: none run; the task runs 1.1's task on the tree and changes no code.
  Caught-by: none; each written document was compared with HEAD's with every digit run masked, and all 370 matched.

## 2. Gates

- [x] 2.1 Run `mix gatehouse.openspec.task_commit remap-line-citations-through-each-diff --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
  Verify: the task commit exited 0.
