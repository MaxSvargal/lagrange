## 1. One list of accounting paths

- [ ] 1.1 Write `coding-loop/FR-952/S3` first in `ops/test/loop_rehearsal_paths_test.exs` (`async: true`): it adds a path to a temporary copy of the data file and expects `Ops.LoopRehearsal.judge/2` to treat it as accounting; red on the base, where `@accounting` is compiled in. Then move `@accounting` and the `agent/` rule to `ops/loop_accounting.exs` read with `:file.consult/1` (design D2). Verify S3 and `loop_rehearsal_scope_test.exs`. Fault-injection: read the file at compile time into a module attribute; the added path is then not seen and S3 must fail. {tokens: 25000}

## 2. The shortcut (`coding-loop/FR-952`)

- [ ] 2.1 After 1.1, write `S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_train_rehearsal_set_test.exs` with a stub `rehearsal_set` command that records it ran and a stub compile; S1 is red on the base, where the command always runs. Then match the diff paths in `Gatehouse.OpenSpec.Land.Train` before the command (design D1, D3). Verify S1, S2 and the rest of that file. Fault-injection: match only the first changed path; a diff whose second path is `runner.ex` must make S2 fail. {tokens: 30000}

## 3. Measure

- [ ] 3.1 {no-behavior: measurement} After 2.1 is on main, read `REHSET` to `REHSET-OK` seconds of three trains and record them with `MEASURED <date>` in `docs/agents/measurements.md` beside design.md, Evidence. Verify each empty set took at most 10 s (proposal.md, Metric). {tokens: 8000}

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate answer-an-empty-rehearsal-set-from-the-diff --strict`. Verify each exits 0. {tokens: 10000}
