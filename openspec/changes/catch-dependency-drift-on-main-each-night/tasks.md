## 1. The report (`testing/FR-1385`)

- [x] 1.1 Split `Gatehouse.DepsAudit.report/5` into structured findings and their rendering (design.md D1), with `deps_audit_test.exs` unchanged and green. Verify `deps_audit_test.exs`. {no-behavior: a refactor graded by the unchanged `deps_audit_test.exs`} {tokens: 8000}
  Verify: `mix test test/gatehouse/deps_audit_test.exs` in packages/gatehouse, file unchanged; not run in the lane (operator mode), the orchestrator's gates run it. `audits/1` reads, `findings/1` judges (each unaccepted advisory carries its writer as `%{cd, command}`), `render/1` writes the lines; `run/1` and `report/5` go through them.
- [x] 1.2 Write `testing/FR-1385/S1` to `S4` first in a new `packages/gatehouse/test/gatehouse/deps_drift_test.exs` (`# protects: testing/FR-1385`) over canned audit and `hex.outdated` outputs, then add `Gatehouse.DepsDrift` and `mix gatehouse.deps_drift [--json]` (design.md D2). Verify S1 to S4 and `deps_audit_test.exs`. Oracle: a report that takes every outdated row fails S3's transitive case; one that trusts `hex.outdated`'s exit status fails S3 or S4. {tokens: 15000}
  Verify: `mix test test/gatehouse/deps_drift_test.exs test/gatehouse/deps_audit_test.exs` in packages/gatehouse, 14 passed on land/speed-1121 (4277171e99); this port onto the non-blocking audit (advisories under `hex_found`, `locked` names) is not run in the lane (operator mode), the orchestrator's gates run it. No test runs an audit or reaches hex: the audits and `hex.outdated` are canned functions.
  Fault-injection: packages/gatehouse/lib/gatehouse/deps_drift.ex -- every `Update not possible` row taken as a candidate, without the `mix.exs` requirement row of `mix hex.outdated PACKAGE`
  Caught-by: packages/gatehouse/test/gatehouse/deps_drift_test.exs:103 -- "a direct dependency's breaking release is a candidate, a transitive one is not" (hpax became a candidate)
  Fault-injection: packages/gatehouse/lib/gatehouse/deps_drift.ex -- a non-zero exit of `mix hex.outdated` taken as "could not run" before the table is read
  Caught-by: packages/gatehouse/test/gatehouse/deps_drift_test.exs:103 -- "a direct dependency's breaking release is a candidate, a transitive one is not" (the task raised on the exit 1 of an outdated table)

## 2. The lane (`coding-loop/FR-804`)

- [ ] 2.1 Write `coding-loop/FR-804/S1` to `S3` first in a new `packages/lagrange_loop/test/lagrange/loop/deps_drift_test.exs` (`# protects: coding-loop/FR-804`) with a bare repository as the server and injected candidate and gate functions, then add `Lagrange.Loop.DepsDrift` and the `deps_drift` command of `mix lagrange.loop` (design.md D3, D4). Verify S1 to S3. Oracle: a run that opens an item for a green lane fails S1; one without the branch check opens a second lane in S3; one that keeps a red lane local fails S2. {tokens: 20000}
  Verify: `mix test test/lagrange/loop/deps_drift_test.exs test/lagrange/loop/mcp_server_test.exs test/lagrange/loop/switches_test.exs` in packages/lagrange_loop, 12 passed. The candidates, the lane and every command are injected; no test reaches hex. The lane is pushed with a plain `git push` to `--remote` (default `server`; the loop host's seat clone passes `origin`), not `LanePush`, which refuses a lane without a green precommit verdict.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/deps_drift.ex -- an inbox item opened for a passed lane too
  Caught-by: packages/lagrange_loop/test/lagrange/loop/deps_drift_test.exs:103 -- "a green bump opens a lane on the server and no item"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/deps_drift.ex -- the check for a lane the server holds dropped
  Caught-by: packages/lagrange_loop/test/lagrange/loop/deps_drift_test.exs:139 -- "a lane the server holds is not opened again"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/deps_drift.ex -- a lane with a red gate not pushed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/deps_drift_test.exs:121 -- "a red bump is pushed and opens one keyed item naming the prepush and its log"

## 3. The timer (`deployment/FR-431`)

- [ ] 3.1 Write `deployment/FR-431/S1` and `S2` first in a new `packages/lagrange_host/test/loop_host_deps_drift_test.exs` (`# protects: deployment/FR-431`) on the role rendering of `loop_host_green_proof_test.exs`, then add the timer and service templates, the task file and `lagrange_loop_deps_drift_schedule` to the `loop_host` role (design.md D5). Verify S1, S2 and the role's other tests. Oracle: a service that runs only the first prepush row fails S2. {tokens: 12000}
  Verify: `mix test --include local_play test/loop_host_deps_drift_test.exs` in packages/lagrange_host, 2 passed; the green proof, coverage map, prepush, nightly tiers, rehearse and logs dir role tests, 65 passed; the prepush branch and repos tests pass. The four `deployment/FR-386` heavy queue scenarios time out at load over 50 with the helper of HEAD as well, so they are a base finding, not this task's. The service runs `lagrange-deps-drift`, which starts `lagrange-prepush ... --deps-drift`: the seat clone at the mirror's main tip runs `mix lagrange.loop deps_drift --remote origin` under its own key, with no verdict row. `lagrange_loop_deps_drift` defaults beside `lagrange_loop_green`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-deps-drift.service.j2 -- the `ExecStart` loop rendered over the first prepush row only
  Caught-by: packages/lagrange_host/test/loop_host_deps_drift_test.exs:208 -- "the service runs deps_drift once in a seat clone of each repository, at its main tip" (one command, not two)
- [ ] 3.2 {person: person/001-converge-and-read-the-first-night.md} Converge the dev server, read the first night's `journalctl --user -u lagrange-deps-drift` and `git -C <mirror> branch --list 'lane/deps-*'`, and record the run's duration and candidates as `MEASURED` in design.md. {no-behavior: a recorded run on the real host; the logic is graded by 2.1 and 3.1}

## 4. Measurement and gates

- [ ] 4.1 Count the 2026-11-19 prepush verdicts that failed at `deps.audit` on lanes whose diff touched no lockfile, and after two weeks the same count and the advisory-to-lane hours, and record them as `MEASURED` in proposal.md's Metric and a row in `docs/agents/measurements.md`. {no-behavior: a measurement} {after: 3.2} {tokens: 8000}
- [ ] 4.2 Run `mix precommit`, `openspec validate catch-dependency-drift-on-main-each-night --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Verify each exits 0. {no-behavior: gate runs} {tokens: 4000}
  Verify: at ba538c661 `mix precommit` exit 0 (tree 803185390ff9), `openspec validate catch-dependency-drift-on-main-each-night --strict` exit 0, `mix gatehouse.openspec.ids` exit 0 (0 collisions), `mix gatehouse.openspec.check` exit 0 (clean).
