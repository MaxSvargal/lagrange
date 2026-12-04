## 1. Contract

- [x] 1.1 Write `contract/provider_filter_test.exs` and `contract/provider_payload_test.exs`, one test per scenario in `contract.yaml`, tagged `@describetag scenario:`. Verify: `mix openspec.ash.verify filter-media-providers-by-declaration` reports remaining work, not `ungradeable`. Oracle: the verify run's report.
  Verify: written, one describe per contract scenario; not run (lane in no-check mode, the orchestrator runs `openspec.ash.verify`).

## 2. Routes and filter

- [x] 2.1 Normalise a route to an ordered list and fold every reader over it (`availability/1`, `tools/0`, `providers/0`, `provider/1`). Verify: the gateway's existing tests pass unchanged, and `model-access/FR-057/S5`. Oracle: the existing suite and the provider chosen.
  Verify: written, not run (lane in no-check mode); graded by the contract tests of task 1.1.
- [x] 2.2 Add the behaviour, read `filter` in the Config module and apply it inside `routed/1`, with a raising filter as a refusal. Verify: `model-access/FR-057/S1`, `S2`, `S3`, `S4`. Oracle: each fake's request store and the run's reserved amount.
  Verify: written, not run (lane in no-check mode); graded by the contract tests of task 1.1.
- [x] 2.3 Close a modality the filter refuses outright. Verify: `model-access/FR-046/S4`, and `FR-046/S1` still passes. Oracle: the tools list.
  Verify: written, not run (lane in no-check mode); graded by the contract tests of task 1.1.

## 3. Operators

- [x] 3.1 Emit `provider_left_out` once per node and log one line, and register the boot warning. Verify: `model-access/FR-058/S2`, `S3`. Oracle: the telemetry handler's count and the boot results.
  Verify: written, not run (lane in no-check mode); graded by the contract tests of task 1.1.

## 4. What a provider receives

- [x] 4.1 Copy inputs to the opaque outbound prefix and presign there. Verify: `model-access/FR-058/S1`. Oracle: the fake's stored request text and a fetch of its URL.
  Verify: written, not run (lane in no-check mode); graded by `model-access/FR-058/S1`. `Objects.copy/3` is a server-side CopyObject; `ProviderInputs.urls/2` copies only with `outbound: true`, so `assets/FR-005/S4` keeps signing the asset key.
- [x] 4.2 Audit each real provider's `submit` for tenant or run fields. Verify: a test over recorded requests finds none, for every provider in `Media.providers/0`. Oracle: the recorded request bodies.
  Verify: `media_provider_payload_audit_test.exs` records what Gemini and OpenAI send for a request carrying a tenant and run id and finds neither; written, not run (no-check mode). Both build their bodies from named fields only.
- [ ] 4.3 Add the lifecycle rule for the outbound prefix to the deployment's store setup. Verify: `mix lagrange.doctor --env prod` reports it present on a configured store, and a dry run names the rule. Oracle: the doctor's output.

## 5. Docs and gate

- [x] 5.1 Document the behaviour and the list form in the package's `usage-rules/api.md`, with a filter that reads a release's list. Verify: `mix gatehouse.api` lists the behaviour. Oracle: the task's output.
  Verify: documented in `usage-rules/images.md` ("Choose a provider by the request's data"); the package has no `usage-rules/api.md`. `api.snapshot` lists `Media.Filter.permit?/2`. `mix gatehouse.api` not run (no-check mode).
- [ ] 5.2 Run `mix precommit` and `mix openspec.ash.verify filter-media-providers-by-declaration`. Verify: both exit 0. Oracle: the exit codes.
