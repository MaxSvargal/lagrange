## 1. Contract

- [x] 1.1 Write `contract/declared_server_config_test.exs` and `contract/declared_server_process_test.exs`, one test per scenario in `contract.yaml`, tagged `@describetag scenario:`. Verify: `mix openspec.ash.verify declare-an-external-mcp-server-on-a-stage` reports remaining work, not `ungradeable`. Oracle: the verify run's report.

## 2. Declaration

- [x] 2.1 Add the behaviour with `name/0` and `spec/1`, and a fake server in the test kit that answers from a script over real stdio. Verify: a test starts the fake by hand and reads a `tools/list` reply. Oracle: the JSON-RPC reply.
- [ ] 2.2 Add the role option under `tools`, with its build-time check and the ceiling raised by one. Verify: `model-access/FR-073/S4` passes, and the ceiling test passes at the new value. Oracle: the compile error's text and `ops/baselines/role_options.ceiling`.

## 3. Process and bridge

- [ ] 3.1 Add the owner process that starts a server under `Confinement`, holds stdin and stdout, bounds stderr and stops with the invocation. Verify: `model-access/FR-074/S2`, `S3`. Oracle: the fake mechanism's received spec and the process's absence.
- [ ] 3.2 Add the proxy route `/mcp/<token>/<server>` forwarding JSON-RPC to the owner, under the existing token. Verify: `model-access/FR-074/S1`, `S4`. Oracle: the fake's recorded stdin and the scripted model's received result.
- [ ] 3.3 Report `cannot_enforce` as an unavailable stage and register the boot warning. Verify: `model-access/FR-074/S5`. Oracle: the stage's outcome and the boot check's result list.

## 4. Launch

- [ ] 4.1 Merge the grant's entry with declared entries in `Invoke`, confine when the map is non-empty, and stop reading a caller's `:mcp_config`. Verify: `model-access/FR-073/S1`, `S2`, `FR-027/S3`. Oracle: the launch's argv.
- [ ] 4.2 Offer declared tools in the `:api` loop through the same route. Verify: `model-access/FR-073/S3`, and `model-access/FR-050/S1` still passes. Oracle: tool names offered per kind.
- [ ] 4.3 Teach `Engine.Manifest.platform_tools/1` not to count a declared server as a platform tool. Verify: its existing tests pass, and a new case with a declared server lists only platform tools. Oracle: the manifest's list.

## 5. Docs and gate

- [ ] 5.1 Document the behaviour in the package's `usage-rules/api.md` with a worked server. Verify: `mix gatehouse.api` lists the behaviour. Oracle: the task's output.
- [ ] 5.2 Add a host test under `requires` that a real bwrap server has no network and no platform credential. Verify: it passes on a Linux gate host. Oracle: the refused connection and the child's environment dump.
- [ ] 5.3 Run `mix precommit` and `mix openspec.ash.verify declare-an-external-mcp-server-on-a-stage`. Verify: both exit 0. Oracle: the exit codes.
