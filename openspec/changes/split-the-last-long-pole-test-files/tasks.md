## 1. Baseline

- [ ] 1.1 {no-behavior: measurement} On the dev1 seat, run `mix gatehouse.durations` and record the median and samples of the four files of the proposal with `MEASURED <date>` and the load in `docs/agents/measurements.md`. Verify the rows are there. {tokens: 8000} {tier: standard}

## 2. The splits (`testing/FR-1365`)

- [x] 2.1 Write `testing/FR-1365/S1` and `S3` first in `packages/gatehouse/test/gatehouse/split_parts_test.exs` (design D3) with the base's test names of the commit gate file; red while the parts do not exist. Then split `githooks_commit_gate_test.exs` into three `async: true` parts (design D1), moving shared helpers to `packages/gatehouse/test/support/commit_gate_fixture.exs`. Verify S1 and the three parts. Oracle: dropping one test from a part, or keeping it in two, fails S1. {tokens: 30000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/split_parts_test.exs` 3 passed; the three parts with the install parts 21 passed, 1 excluded (`:scratch_project`, as on the base) in 1237 s at load 70 on dev2 (130.17.17.61), 2026-11-24. S1 was red while the original stood beside its parts ("still exists beside its parts"). As built (design D2): each gatehouse part loads its `test/support/*.exs` fixture with `Code.require_file/2` at its top instead of a line in `test_helper.exs`, because this repository's `test_integrity` counts `test_helper.exs` as a test file and refuses an agent's edit of it in a commit with no `lib/` change; the fixtures still live under `test/support`.
  Fault-injection: packages/gatehouse/test/gatehouse/githooks_commit_gate_standing_test.exs -- the test "a verdict that stands on the staged tree runs no step" renamed, so the parts lack one test of the original; and a test of the install file kept in two parts
  Caught-by: packages/gatehouse/test/gatehouse/split_parts_test.exs:178 -- "parts hold [nil: \"a verdict that stands runs no step\"] beyond and lack [...]"; the duplicate fails the same line
- [x] 2.2 After 2.1, split `packages/lagrange_host/test/host_probe_loop_test.exs` into three `async: false` parts by describe (FR-251 S1 to S3; FR-251 S4 to S6 and SCR-003; the `LoopProbe` units, FR-253 and FR-255), moving the fixtures to `packages/lagrange_host/test/support/host_probe_fixture.ex`; add its names to `split_parts_test.exs`. Verify S1, S3 and `(cd packages/lagrange_host && mix test test/host_probe_loop*)`. Oracle: a part without the sync reason comment fails S3. {tokens: 35000}
  Verify: `cd packages/lagrange_host && mix test test/host_probe_loop*` 21 passed (the three parts and `host_probe_loop_source_test.exs`) in 71 s; S1 and S3 green. Test bodies compared line by line with the base file: only `defp` to `def` in the fixture and the module headers differ.
  Fault-injection: packages/lagrange_host/test/host_probe_loop_units_test.exs -- its `# Sync: cwd` reason line removed
  Caught-by: packages/gatehouse/test/gatehouse/split_parts_test.exs:255 -- "host_probe_loop_units_test.exs: sync reason nil"
- [x] 2.3 After 2.1, split `packages/lagrange_host/test/loop_host_unit_restart_test.exs` into two `async: true` parts (FR-284 S1 and S2; S3 and S4), fixtures to `test/support/unit_restart_fixture.ex`; add its names to the guard. Verify S1 and the parts. Oracle: as 2.1. {tokens: 20000}
  Verify: S1 and S3 green. The two parts are `:local_play` as the base file was; on dev2 `LagrangeHost.LocalPlay` refuses every play (`/etc/lagrange/host-converged`, `deployment/FR-304`), so with `--include local_play` all 6 fail in setup there, as the base file does. The 178 gate seat runs them.
  Fault-injection: packages/lagrange_host/test/loop_host_unit_restart_quiet_test.exs -- the test "a check run restarts nothing" renamed (one test dropped from its part)
  Caught-by: packages/gatehouse/test/gatehouse/split_parts_test.exs:178 -- "parts hold [{\"deployment/FR-284/S3\", \"a check run restarts\"}] beyond and lack [...]"
  Pending: the two parts on a host where a local play runs (the 178 gate seat, the Mac or a container).
- [x] 2.4 Only after `run-the-sync-test-modules-async-and-split-the-long-poles` is on main: split `packages/gatehouse/test/mix/tasks/gatehouse_install_test.exs` into two parts (the Phoenix project and Claude settings tests; the rest) on its new text, keeping its async flag; add its names to the guard. Verify S1, S3 and both parts. Oracle: as 2.1. {tokens: 25000}
  Verify: `run-the-sync-test-modules-async-and-split-the-long-poles` has every code task on main (8712d72ee; only its measurements 0.1 and 7.2 are open). Both parts green in the run of 2.1; S1 and S3 green. `ops/seams.exs` `tmp_dir` row moved to the Phoenix part, which holds the `phx.new` project.
  Fault-injection: the original `gatehouse_install_test.exs` kept beside its parts, and a test of it kept in two parts
  Caught-by: packages/gatehouse/test/gatehouse/split_parts_test.exs:173 -- "gatehouse_install_test.exs still exists beside its parts"; packages/gatehouse/test/gatehouse/split_parts_test.exs:178 for the duplicate
  Decision: the split made two `node_global` modules of one, so the gatehouse count rose to 15 over its `sync 14` row (ops/test/serial_targets_test.exs:43, `testing/FR-1336/S1`, in the landing prepush). The row stays; `package_surface_cache_test.exs` turns async instead, as its reason no longer holds: it traces `Code.string_to_quoted/2` in a trace session of its own (OTP 27), as `ignored_tree_walks_test.exs` does, so a neighbour's call pattern on the same function leaves it alone. Its `process_internals` row in `ops/seams.exs` goes too, as the rule no longer matches it (the 178 gate's `hygiene_permitted`).
  Fault-injection: `PackageSurface.facts/1` scans each file without the source cache
  Caught-by: packages/gatehouse/test/gatehouse/package_surface_cache_test.exs:99 and :114; beside an async neighbour that toggles the node's pattern on `Code.string_to_quoted/2` 400 times, the module stays green over 10 runs

## 3. Items

- [x] 3.1 After 2.3, write `testing/FR-1365/S2` in `split_parts_test.exs` over `Gatehouse.Tests.Lanes` item planning with recorded times above the floor for each part (the fake store of `small_item_merge_test.exs`); it lists each part as an item and no original. Verify S2. Oracle: a floor above the parts' times merges them and fails S2. {tokens: 15000}
  Verify: `mix test test/gatehouse/split_parts_test.exs` S2 green: with a 30 s floor and 60 s recorded per file, each part of the four splits is its own item and no original is listed.
  Fault-injection: packages/gatehouse/test/gatehouse/split_parts_test.exs -- the floor raised to 300 s, above the parts' recorded times
  Caught-by: packages/gatehouse/test/gatehouse/split_parts_test.exs:243 -- "githooks_commit_gate_test.exs: items [[record, standing, shadow]]", the three parts merged into one item

## 4. Measure

- [ ] 4.1 {no-behavior: measurement} After 2.3 reaches the dev1 seat, record three runs' times of every part beside 1.1 and compare with proposal.md, Metric. {tokens: 8000} {tier: standard}

## 5. Gates

- [x] 5.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate split-the-last-long-pole-test-files --strict`. Verify each exits 0. {tokens: 10000}
  Verify: precommit green on the 178 lane gate at 6158e16b8 (base main 8712d72ee, tree 8c3d8e567ffa), exit 0; `mix gatehouse.openspec.ids` exit 0 (id collisions: 0); `mix gatehouse.openspec.check` exit 0 (openspec: clean); `openspec validate split-the-last-long-pole-test-files --strict` valid. The measurements 1.1 and 4.1 stay open.
