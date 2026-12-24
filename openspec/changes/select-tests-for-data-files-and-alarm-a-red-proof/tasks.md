## 1. Data files in test selection (`testing/FR-1434`)

- [ ] 1.1 Write `testing/FR-1434/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/closure_priv_test.exs` with a `# protects:` header over a fixture tree of two packages, the `settings:` option and `affected/3`; S1 is red on the base, where a SKILL.md change selects no test. Then add the header and directory-literal edges and the package fallback of design D1 to `Gatehouse.Tests.Closure.affected_in/3` for both graph modes, with the `--explain` causes. Verify S1 to S3, `closure_test.exs` and `closure_triggers_test.exs`. Fault-injection: drop the fallback; S3 selects nothing and goes red. Caught-by: `testing/FR-1434/S3`. Oracle: a fallback over every package fails S3's no-other-package check; a header parser that ignores the indented header of `claude_plugin_test.exs` leaves S1 to the package fallback and fails its `header` cause. {tokens: 45000} {tier: standard}
- [ ] 1.2 {no-behavior: measurement of 1.1 on the real tree} Run `mix gatehouse.affected --since 360e6dc89^ --explain` in a throwaway worktree at 360e6dc89 and record that `claude_plugin_test.exs` is selected. Verify the line names it. {tokens: 5000} {tier: standard}

## 2. Complexity blocks a worsened line (`testing/FR-1435`)

- [ ] 2.1 After `fit-every-package-under-its-complexity-ceiling` task 1.2, write `testing/FR-1435/S1` to `S4` first in `packages/gatehouse/test/gatehouse/complexity_block_test.exs` with a `# protects:` header over the fixture repository of `limits_diff_test.exs`; S1 is red on the base, where the step reports and exits 0. Then make `Gatehouse.Complexity.blocking?/0` true and fail only on `Gatehouse.Limits.worsened/2` lines of touched packages (design D3). Verify S1 to S4, `complexity_test.exs` and `testing/FR-059`'s scenarios. Fault-injection: fail on every overflow of a touched package; S2 goes red. Caught-by: `testing/FR-1435/S2`. Oracle: rows read at the head pass S4 and fail it; an untouched package graded fails S3. {tokens: 40000} {tier: standard}

## 3. The nightly alarm (`deployment/FR-514`)

- [ ] 3.1 Write `deployment/FR-514/S1` to `S3` first in `packages/lagrange_host/test/loop_host_green_alarm_test.exs` with a `# protects:` header, stub `lagrange-green` and `lagrange-verdict` on `PATH` and a temporary `XDG_RUNTIME_DIR`, as `loop_host_green_proof_test.exs` builds them; S1 is red on the base, where no `lagrange-green-all` exists. Then add `files/lagrange-green-all` and `files/lagrange-green-alarm` by design D2. Verify S1 to S3 and `loop_host_green_proof_test.exs`. Fault-injection: stop at the first failed repository; S1's second stub does not run and S1 goes red. Caught-by: `deployment/FR-514/S1`. Oracle: an alarm that exits 0 when the row fails passes S3's log check but fails its exit status. {tokens: 35000} {tier: standard}
- [ ] 3.2 After 3.1, write `deployment/FR-514/S4` first in the same file over the role render of `loop_host_green_proof_test.exs`; red on the base, where the unit holds `ExecStart=-`. Then change `lagrange-green-full.service.j2` to one `ExecStart=` of the entry with `OnFailure=`, add `lagrange-green-alarm.service.j2`, and install both scripts in the role. Verify S4 and the role's idempotence test. Fault-injection: keep the `-` prefix on the new line; S4 goes red. Caught-by: `deployment/FR-514/S4`. Oracle: an alarm unit that names itself in `OnFailure=` fails the S4 render check. {tokens: 25000} {tier: standard}
- [ ] 3.3 {no-behavior: documentation} Add the selection causes, the complexity block and the alarm to `packages/gatehouse/CHANGELOG.md`, `packages/lagrange_host/CHANGELOG.md` and `docs/agents/gates.md`. Verify `mix precommit` passes `doc_links`. {tokens: 6000} {tier: standard}

## 4. Host

- [ ] 4.1 {person: person/001-converge-dev1-green-alarm.md} {no-behavior: host wiring graded by 3.x} After 3.2, converge dev1 and check `systemctl --user cat lagrange-green-full.service` shows no `-` and the `OnFailure=` line. Verify the second converge reports no change. {tokens: 5000} {tier: standard}

## 5. Measurement

- [ ] 5.1 {no-behavior: a measurement} Two weeks after 1.1 and 4.1 land, record with `MEASURED <date>` in `docs/agents/measurements.md`: priv edits by selection cause, package fallback runs and their test counts, alarm rows written, and complexity refusals. Verify the row names all four. {tokens: 10000} {tier: standard}

## 6. Gates

- [ ] 6.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate select-tests-for-data-files-and-alarm-a-red-proof --strict`. Verify each exits 0, or names only findings the base holds on its own. {tokens: 10000} {tier: standard}
