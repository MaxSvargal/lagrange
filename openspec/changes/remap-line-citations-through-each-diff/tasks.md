## 1. Remap line citations

- [ ] 1.1 Write a test first in `packages/gatehouse_openspec/test/`. Use a repository whose change cites `lib/a.ex:10`, then a commit that adds three lines above line 10 and one that edits line 10 of a second cited file. `--remap --write` turns the first citation into `lib/a.ex:13` and prints the second as needing a reader, unchanged. Then write the task on `Gatehouse.OpenSpec.Citations`'s citation pattern and add it to `mix fix`. Verify `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test`. {tokens: 60000}
- [ ] 1.2 Run `mix gatehouse.openspec.citations --remap --write` on the tree. Commit the shifted citations with the task. A citation printed as needing a reader goes into the hand-back, not into an edit. Verify `mix gatehouse.step proposal_checks` passes. {tokens: 30000}

## 2. Gates

- [ ] 2.1 Run `mix gatehouse.openspec.task_commit remap-line-citations-through-each-diff --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
