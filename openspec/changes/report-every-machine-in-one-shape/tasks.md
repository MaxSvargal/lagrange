## 1. Sources (`observability/FR-024`)

- [ ] 1.1 Write `observability/FR-024/S1` to `S3` first in `packages/lagrange_observability/test/lagrange/observability/source_test.exs`; red with no `Source`. Then add `Lagrange.Observability.Source` with `enroll` (token generated, hash kept, token returned once in the result metadata), `revoke`, the token lookup and the derived `status` (design D3), its migration, and the enroll and revoke calls from converge. Verify S1 to S3. The orchestrator's enrollment on connect lands with `connect-the-orchestrator-to-its-loop-hosts`. Oracle: a lookup that trusts the batch's `host.name` over the token keeps S1's batch as B's. {tokens: 40000}

## 2. Ingest (`observability/FR-023`, `FR-015`)

- [ ] 2.1 After 1.1, write `observability/FR-015/S1` to `S3` and `FR-023/S1`, `S2` first in `test/lagrange/observability/ingest_test.exs`, posting OTLP JSON fixtures to the plug; red with no route. Then add the OTLP JSON decoder, `Batch` and its `receive` action with the `once_per_sequence` identity, the allowlist and counters (design D2, D4), and the route through `Lagrange.Extension.routes/0`. Verify the five scenarios. Oracle: an allowlist check after storing instead of before keeps `process.executable.path` in S2. {tokens: 50000}

## 3. Agent (`observability/FR-016`, `FR-023/S3`)

- [ ] 3.1 After 2.1, write `observability/FR-016/S1` to `S3` and `FR-023/S3` first in `test/lagrange/observability/agent_test.exs`, against a local ingest and a fixture `events.jsonl`; red with no task. Then add `mix lagrange.observe.agent`: the `:os_mon` sampler, the events forwarder with its offset, the disk buffer and the sequence epoch (design D5). Verify the four scenarios on macOS and in the Linux CI job. Oracle: a forwarder that keeps its offset in memory only sends all four rows in S3. {tokens: 50000}
- [ ] 3.2 After 3.1, add `lagrange-observe.service` to the `alerting` role of `packages/lagrange_host`, with the token from the host's env file, and its Molecule assertion that the unit is active. Verify `mix host.rehearse alerting`. Oracle: a unit that passes the token in `ExecStart` fails the assertion that argv holds no token. {tokens: 25000}

## 4. Prove

- [ ] 4.1 {no-behavior: measurement} After 3.2, converge the dev server and connect the developer Mac's orchestrator, run the agent on both for an hour, and record batches per source, bytes per batch and dropped counts as `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000}
- [ ] 4.2 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix openspec.check` and `openspec validate report-every-machine-in-one-shape --strict`. Verify each exits 0. {tokens: 15000}
