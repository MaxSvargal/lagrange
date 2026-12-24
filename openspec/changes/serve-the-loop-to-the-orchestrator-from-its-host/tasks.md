## 1. The client as an MCP server (target: an MCP status under 5 s on the loop host, 0 Mix processes started)

- [ ] 1.1 Write `coding-loop/FR-774/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/served_mcp_test.exs`, with a watch serving a fixture loop, a `mix` stub on `PATH` that records each call, and a held build lock. All are red on the base, which has no `mcp` mode in the client. Then add the mode, the `tools` request to the watch, and the `serverInfo` fields (design D1). Verify S1 to S3. Oracle: a client that execs `mix` for an unserved tool fails S1's stub check. {tokens: 60000} {tier: standard}

## 2. The orchestrator's routine served (target: every call of the skill's opening and routine answered by the watch)

- [ ] 2.1 Write `coding-loop/FR-775/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/served_routine_test.exs`, comparing each served command's output and exit code with the Mix command's on one fixture loop. Both are red on the base. Then add the six commands to the watch's served set (design D2). Verify S1 and S2. Oracle: a served `brief` that drops the ledger section fails S1. {tokens: 60000}

## 3. Entries and the empty loop (target: 0 entries that start Mix or reach an empty loop unreported)

- [ ] 3.1 Write `coding-loop/FR-776/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/served_entry_test.exs`, with scratch user-scope settings for the three harnesses and a fixture loop with no run. All are red on the base. Then change the install's entry line, the `--check` reads and the empty-loop prefix of `Lagrange.Loop.Mcp` (design D3). Update `references/tools.md` of the orchestrator skill to the new entry. Verify S1 to S3. Oracle: a check that reads only the entry name, not its command, passes S2. {tokens: 50000} {tier: standard}

## 4. The orchestrator's key (target: an orchestrator key that runs only `lagrange-loop`)

- [ ] 4.1 Write `deployment/FR-554/S1` and `S2` first in `packages/lagrange_host/test/lagrange_host/orchestrator_key_test.exs`, rendering `gate_clients.yml` with one orchestrator key and running the `--ssh` dispatcher with two original commands. Both are red on the base. Then add the variable, the task and the dispatcher (design D4). Verify S1 and S2. Oracle: a dispatcher that matches `lagrange-loop` anywhere in the command passes S2's `rm` case. {tokens: 30000} {tier: standard}

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate serve-the-loop-to-the-orchestrator-from-its-host --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
