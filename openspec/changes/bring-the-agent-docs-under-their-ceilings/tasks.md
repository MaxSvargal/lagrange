## 1. Rule counts

- [x] 1.1 Find the two rule paragraphs counted but not recorded (design D4) and keep or fold each; set `docs/agents/rules.count` in the same commit when one is kept. Verify `mix docs.rules` no longer reports the rule count. Oracle: setting the count to 54 with no paragraph named passes the same report, so the commit message names each kept paragraph and its file.
  Verified: `git log -p 736546bb5..` on `docs/agents/` names the two: `testing-runs.md` "A lane worktree's `deps/` comes from the gates' preparation" (kept, cited `ops/test/seed_builds_test.exs`) and `codemap.md` "Spec ids" (a decision record, reworded with no rule word, so not a rule). With `testing-fixtures.md`'s duplicate dropped (1.2), `mix docs.rules` counts 52, the recorded number, and reports no count. {no-behavior: doc text and a count file; no logic to inject a fault into}
- [x] 1.2 Turn one `(unenforced)` rule into a `(check: <step or test>)` citation, adding the test or step it needs, or drop a rule that a gate already enforces under another paragraph. Verify `mix docs.rules` reports at most 39 unenforced rules and `mix openspec.check` passes. Oracle: retagging a rule `(check: ...)` with a step that does not enforce it passes the count, so the cited step or test must fail on a fixture that breaks the rule, named in the task note.
  Verified: dropped `testing-fixtures.md`'s "A `:machine_global` module left `async: false` carries `# Sync:`" and "never `put_env/3`" sentences, which restate `testing-practices.md`'s `# Sync:` rule (check: package_tests; the line now names the `<name> -- <cause>` form and `testing/FR-081`) and `testing.md`'s OS-environment rule (check: test_put_env). The fixture that breaks the kept rule: `packages/gatehouse/test/gatehouse/tests/suite_checks_test.exs:36`, an `async: false` module with no `# Sync:` line, fails `Gatehouse.Tests.SuiteChecks` under `package_tests`. `mix docs.rules` reports 38 unenforced; `--write` lowered the ceiling to 38. {no-behavior: doc text and a ceiling file; no logic to inject a fault into}

## 2. Bytes

Each task: move or cut text by design D1, then `mix docs.rules --write`. Verify the doc is absent from `mix docs.rules`'s byte findings and its row did not rise (`git diff docs/agents/bytes.ceiling` shows no `+` row above its `-` row). Oracle for every task: a row edited up passes the report, so the diff check is part of verification.

- [x] 2.1 `docs/agents/measurements.md` (2,525 bytes over): move older records to `docs/measurements/2026.md` by design D2 and update each citation of a moved record.
  Verified: `measurements.md` keeps one `MEASURED <date>` summary per section with a pointer; the full older records and the per-step table moved to `docs/measurements/2026.md`, the 2026-11-05 suite records (seeds included) to `keep-the-package-suites-honest/design.md` "Measurements", where that change's ticked notes look. `testing-evidence.md`'s one citation now names `2026.md`. 3,326 bytes; the row fell from 5,768. {no-behavior: doc text moved; no logic to inject a fault into}
- [x] 2.2 `docs/agents/conventions.md` (767 over) and `docs/agents/testing-tiers.md` (3 over).
  Verified: conventions 15,525 (row 15,533 to 15,525), tiers 3,546 (3,548 to 3,546). The two-namespace text points at `domain.md`, which states it in full; the ceiling paragraph points at `gates.md` "Ratchets" and keeps `testing/FR-059`; change names, the call-class list and the empty "Testing" stub cut. {no-behavior: doc text; no logic to inject a fault into}
- [x] 2.3 `docs/agents/testing-fixtures.md` (528 over), `docs/agents/testing-practices.md` (101 over) and `docs/agents/testing-evidence.md` (5 over).
  Verified: fixtures 8,438 (row 8,446 to 8,438), practices 5,571 (5,607 to 5,571), evidence 9,292 (9,298 to 9,292); restatements and change names cut, the `Ops.TestPutEnv` paragraph tightened, no rule lost. {no-behavior: doc text; no logic to inject a fault into}
- [x] 2.4 `docs/agents/testing-runs.md` (535 over) and `docs/agents/testing.md` (525 over).
  Verified: testing-runs 7,264 (row 7,357 to 7,264), testing 7,111 (7,436 to 7,111). The Axonn timeout record (MEASURED 2026-09-15) and Axonn's tracing tests moved to `docs/measurements/2026.md` with pointers; the push-hook paragraph points at `gates.md` "Push"; the journey steps, act placement, hooks and waits moved to `packages/lagrange_test_kit_web/usage-rules.md`, which owns `LagrangeWeb.Journey`; the tier table is unchanged for `port_conformance_test.exs`. {no-behavior: doc text moved; no logic to inject a fault into}
- [ ] 2.5 `docs/agents/codemap.md` (106 over) and `docs/agents/gates.md` (1,827 over), by design D3.

## 3. Gates

- [ ] 3.1 Run `mix docs.rules`, `mix precommit` and `mix openspec.check`. Verify `docs.rules` prints no finding.
