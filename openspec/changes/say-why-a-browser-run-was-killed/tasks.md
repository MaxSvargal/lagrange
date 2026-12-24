## 1. The report

- [ ] 1.1 Write `sandbox/FR-306/S2`, `S3` and `S4` first in `packages/lagrange_browser/test/browser_sandbox_kill_report_test.exs`, with a stand-in mechanism whose `execute/3` returns the scenario's status and a `:run` stand-in that records its calls; S2 and S4 are red on `main`, where the text is the stderr alone. Then add `exec/4` with `:run` and the report by design D1 to D3. Verify S2 to S4 and `browser_sandbox_test.exs`. Oracle: a report that runs on every nonzero status passes S2 and S4 and fails S3; one that raises on a failed inspect fails S4. {tier: standard}
- [ ] 1.2 Write `sandbox/FR-306/S1` first in the same file under `@tag :integration_docker`: open a Docker browser sandbox, run `sleep 30`, and `docker kill` its container from a task after 2 s; red on `main`, where the text is empty. Then verify it passes with task 1.1's code. Oracle: with the inspect line removed from the report, S1 fails on `container exited`.

## 2. Consumers

- [ ] 2.1 After Axonn's pin carries this change, record in this task the report line of the next exit 137 in Axonn's capture journey test, with its date and the load, and name the cause it points to: a stopped container, a gone one, or a running container with `OOMKilled false`, which points at the host-side client. {tier: standard}
  {no-behavior: observation only}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate say-why-a-browser-run-was-killed --strict`. Verify each exits 0. {tier: standard}
  {no-behavior: gate runs; no logic}
