## 1. Tests first

- [x] 1.1 In `packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs`,
  write `verification/FR-1290/S1` to `S4` over the existing fixture and
  `mix` recorder, each tagged `subject:` with its id, and add
  `verification/FR-1290` to the file's `# protects:` header. Run them on
  the base: S1, S2 and S4 are red (the hook formats or refuses the
  contract test), S3 is red (the merge commit's contract test is
  reformatted). Verify: `(cd packages/gatehouse && mix test
  test/gatehouse/githooks_pre_commit_test.exs)` shows the four red for
  that reason and FR-1101/S1 to S3 green. {no-behavior: tests only; the
  behaviour lands in 2.1}
  Verified 2026-11-15 on the hook as
  `format-a-commit-without-compiling-the-dev-env` leaves it: 6 of 10;
  S1, S2 and S3 red on the committed contract test reformatted, S4 red on
  the commit refused (exit 1); FR-1101/S1 to S3 and that change's three
  no-compile tests green.

## 2. The hook formats only the inputs

- [x] 2.1 Add `packages/gatehouse/priv/githooks/format-inputs.exs` by
  design D1 and D2, and pipe the hook's staged list through it before
  the clean and partial split by D3 and D5, on top of the hook as
  `format-a-commit-without-compiling-the-dev-env` leaves it (D7). The
  hook is a protected path: hand the edit to the orchestrator as a
  patch if the lane cannot write it. Verify: FR-1290/S1 to S4 and
  FR-1101/S1 to S3 green, and that change's no-compile test green.
  Oracle: with the pipe removed from the hook, S1, S3 and S4 fail; with
  the helper reading only the root `inputs` and ignoring
  `subdirectories`, S2 fails on `priv/repo/migrations/1_a.exs`; with the
  helper printing every path, S1 fails on the recorded `mix` call.
  Verified 2026-11-15: `(cd packages/gatehouse && mix test
  test/gatehouse/githooks_pre_commit_test.exs
  test/gatehouse/commit_msg_repair_test.exs
  test/gatehouse/githooks_test.exs)` 23 of 23: FR-1290/S1 to S4,
  FR-1101/S1 to S3, the three no-compile tests and a D5 test (a
  `.formatter.exs` that raises refuses with `pre_commit.format_failed`
  and starts no `mix`). The `verification/FR-1102/S2` fixture in
  `commit_msg_repair_test.exs` gains the helper and a `.formatter.exs`
  naming `lib/**/*.ex`, since a tree with no formatter file has no inputs.
  Fault-injection: packages/gatehouse/priv/githooks/pre-commit -- the `format-inputs.exs` pipe became `if false; then` (no filter)
  Caught-by: packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs -- "a staged file outside the inputs is left unchanged", "a merge commit keeps a merged file outside the inputs", "a partly staged file outside the inputs is not refused" (and S2, D5)
  Fault-injection: packages/gatehouse/priv/githooks/format-inputs.exs -- `subdirectories` ignored (`for sub <- []`)
  Caught-by: packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs -- "an input file is still formatted" (`priv/repo/migrations/1_a.exs` left unformatted)
  Fault-injection: packages/gatehouse/priv/githooks/format-inputs.exs -- the member filter passed every path
  Caught-by: packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs -- "a staged file outside the inputs is left unchanged" (and S2, S3, S4)
- [x] 2.2 Add a cross-check test, tagged `verification/FR-1290/S2`: copy
  a fixture with root and subdirectory inputs, several unformatted files
  inside and outside them, run `mix format` with no argument on the
  copy, and assert the files it changed equal the helper's output for
  the full file list. Verify: green on Elixir 1.20.4. Oracle: a helper
  that expands without `match_dot: true` fails on a fixture input under
  a dot directory.
  Verified 2026-11-15 on Elixir 1.20.4: "the helper's members are what
  mix format with no argument formats" green, 12 of 12 in the file. Every
  Elixir file of its tree is written unformatted, the formatter files
  and `mix.exs` included, so the files `mix format` changes are exactly
  its members.
  Fault-injection: packages/gatehouse/priv/githooks/format-inputs.exs -- `Path.wildcard(..., match_dot: true)` became `Path.wildcard(...)`
  Caught-by: packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs -- "the helper's members are what mix format with no argument formats" (misses `lib/.hidden/b.ex` and `.formatter.exs`)

## 3. Measure and document

- [x] 3.1 In a RESHER checkout, time the helper over a staged list of
  forty paths, five runs, and record the median as `MEASURED <date>` in
  `docs/agents/measurements.md` under the formatting hook. Verify: the
  entry names host, load and median; above one second, open the D1
  alternative as a follow-up. {no-behavior: a measurement}
  Verified: `docs/agents/measurements.md`, "The formatting hook",
  MEASURED 2026-11-15: owner's Mac, load 24 to 26, median 0.33 s in the
  RESHER worktree `format-contracts`, read only; under one second, so no
  follow-up.
- [x] 3.2 Update the `pre-commit` line in `docs/agents/gates.md` to say
  the hook formats the staged files in the formatter inputs
  (`verification/FR-1290`), and add an entry to
  `packages/gatehouse/CHANGELOG.md`. Verify: `mix docs.rules` exits 0.
  {no-behavior: docs}
  Verified 2026-11-15: `mix docs.rules` exit 0. Also updated: the hook
  line of `packages/gatehouse/usage-rules.md`, and the two measurements
  moved to `docs/measurements/2026.md` with one short line left in
  `docs/agents/measurements.md`, which was already over its byte row.

## 4. Gates

- [x] 4.1 Run `mix precommit`, `openspec validate
  format-only-the-formatter-inputs-at-commit --strict`,
  `MIX_ENV=test mix gatehouse.openspec.check` and `mix
  gatehouse.openspec.ids`. Verify: each exits 0. {no-behavior: gate
  runs}
  Verified 2026-11-15: `mix precommit` green on this tree, `openspec
  validate format-only-the-formatter-inputs-at-commit --strict` valid,
  `MIX_ENV=test mix gatehouse.openspec.check` "openspec: clean", `mix
  gatehouse.openspec.ids` "id collisions: 0", each exit 0;
  `verification/FR-1290` claimed for this branch.
