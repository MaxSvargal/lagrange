## 1. Start admission

- [ ] 1.1 Write `deployment/FR-395/S1` to `S4` first in `packages/lagrange_host/test/loop_host_prepush_load_test.exs`, with the stub bins of `loop_host_prepush_queue_test.exs` and a `LAGRANGE_PREPUSH_LOADAVG` file the fake `mix` rewrites between readings; red while the unit reads no load. Then add the wait and the two load lines to the unit's inline script in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush` by design D1, and `PREPUSH_START_LOAD` (unset reads `nproc`, as `lagrange-lane-gate` does) and `PREPUSH_START_WAIT` to `defaults/main.yml` and `templates/prepush.env.j2`. Verify S1 to S4 and the existing prepush tests. Fault-injection plan: read the one-minute field; S1's reader file, which differs in its first and second fields, fails. Second: wait on an unreadable load; S4 times out. Oracle: a unit that always starts at once passes S2 and S4 and fails S1. {tokens: 35000}

## 2. Per-project skips

- [ ] 2.1 Write `testing/FR-1289/S1` to `S4` first in `ops/test/gates/static_skip_test.exs` beside task 12.1 of `slim-the-docker-tier`, with fixture packages and a fake compile that writes a marker per package; red while every package compiles. Then key `Runs.packages_compile_alone/0` and the starter run by design D2. Verify S1 to S4 and `testing/FR-1125`'s scenarios. Fault-injection plan: leave the path dependencies out of the hash; S1's dependent package is skipped and S1 fails. Second: record a pass on failure; S3 fails. Oracle: a step that skips every package passes S2 and fails S1. {tokens: 40000}
- [ ] 2.2 Write `testing/FR-1290/S1` to `S3` first in `static_skip_test.exs`; red while `gettext` extracts every package and the prepush passes `--all`. Then key `Runs.catalogues/0` per package by design D2, drop `--all` from the prepush's `openspec.check` step and pass it through under `mix prepush --all` by design D3. Verify S1 to S3 and `ops/test/openspec_check_verdict_test.exs`. Fault-injection plan: keep `--all` in the prepush command; S2's command line check fails. Second: skip a check with no `paths:`; S2's run check fails. Oracle: a `gettext` keyed on the whole step passes S3 and fails S1 on the unchanged packages. {tokens: 35000}

## 3. Test totals in the log

- [ ] 3.1 Write `testing/FR-1291/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/lane_totals_test.exs` over a recorded lane and a durations store; red while no totals line is printed. Then print the totals line in `Gatehouse.Tests.Lanes` and add `SerialReport.step_rows/1` by design D4. Verify S1 to S3 and the existing `serial_report_test.exs`. Fault-injection plan: count tests per module instead of per lane; S1 fails on 3. Second: print ten rows in every gate; S3 fails. Oracle: a line without the sync count passes S2 and fails S1. {tokens: 25000}

## 4. Docs

- [ ] 4.1 Document `PREPUSH_START_LOAD` and `PREPUSH_START_WAIT` in the helper's header and `packages/lagrange_host/README.md`, and the prepush's `openspec.check` scope in `docs/agents/` gate notes where `mix prepush` is described. Verify `mix precommit`'s `package_surface` and `doc_links` steps pass. {no-behavior: docs} {tokens: 8000}

## 5. Test tree

- [ ] 5.1 Split `packages/lagrange_host/test/loop_host_prepush_test.exs` and `loop_host_checkouts_test.exs` by design D5 into modules of whole `describe` blocks, each with its own `# protects:` line, moving shared stubs to `LagrangeHost.LoopHostCase`. Verify the 31 and 22 tests all run and pass under their new files, `mix gatehouse.durations --serial` shows no split part over 40 s, and `mix test` in `packages/lagrange_host` is green. {no-behavior: tests moved between files, none changed} {tokens: 30000}
- [ ] 5.2 Set the `sync` row of `packages/lagrange_kernel/test.ceiling` to the measured count (62 at `3cefcaf`, or the count the check prints when the task runs) with the tail `# change: spend-the-prepush-on-what-changed`. Verify the package test check prints no `sync` finding for `lagrange_kernel`. {no-behavior: a ceiling row records a measure} {tokens: 3000}

## 6. Gates

- [ ] 6.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate spend-the-prepush-on-what-changed --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
