## 1. The wire (ship now)

- [x] 1.1 Write `gateway_wire_versions_test.exs` and its peer helper in `lagrange_hosting`, and add `ops/baselines/gateway_wire.tsv` with a row for d09d6f46 and the `gateway_wire` tier with its `prepush` lane in `ops/tiers.exs`; verify the lane runs the test once per ref and caches the build; oracle: at the current pin 1bd29983, S4 fails with `{:gateway_raised, "key :listed not found..."}` and S5 with `:bad_frame` or a timeout.
- [x] 1.2 In FoundryStack/ex_sandbox, branch `gateway-wire-v3` from `sandbox-gateway` at 1bd29983, not from `main`. Add `ExSandbox.Gateway.Wire`, version 3, the client's single-version offer, the server's version 2 normalization and `@v2_fields` replies, and the named refusal; verify ex_sandbox's own suite and `hosting/FR-002/S1` to `S3` in `gateway_wire_test.exs` with the dep overridden to the branch by path; oracle: with `from_wire/1` reading a missing key as `nil`, S2 fails.
- [x] 1.3 Pin the branch's commit in the `lagrange_hosting`, `lagrange_browser` and `lagrange_model_access` `mix.exs` files and add a 1bd29983 row to `gateway_wire.tsv`; verify `hosting/FR-002/S4` and `S5` against both rows, and the hosting and browser suites.

## 2. The cutover check

- [x] 2.1 Write `GATEWAY_WIRE` in `cmd_build` and `build_gateway` from each release's own ex_sandbox ebin, and add `gateway_wire` and `gateway_compatible` to `gateway.sh`; verify in `release_build_test.exs` that a fixture release and a fixture gateway each record their versions and a release without ex_sandbox records none, and in `release_gateway_wire_test.exs` that a directory with no file reads `2 1`.
- [x] 2.2 Call `gateway_compatible` in `cmd_activate` and `cmd_rollback` while the gateway unit is active; verify `deployment/FR-222/S1`, `S2` and `S4` in `release_gateway_wire_test.exs` against a fixture gateway root; oracle: on `main`, S1's fixture starts the idle slot.
- [x] 2.3 Verify `deployment/FR-222/S3` against `gateway_compatible` with a serving release at 2 and a gateway at `4 3`; oracle: with the function returning success unconditionally, S3 fails.
- [x] 2.4 In `packages/lagrange_host/priv/bin/gateway-switch.sh`, which `encapsulate-the-sandbox-libraries` adds and whose task 5.1 deletes Axonn's `ops/host/deploy.sh --gateway`, call `gateway_compatible` on `/opt/<product>/deployed/current` and `$GATEWAY_ROOT/<locked>` after `deploy_begin` and before `current` moves and `systemctl restart`, and exit naming both; land it in whichever of the two changes merges second; verify `deployment/FR-222/S3` in `host_gateway_test.exs` with fixture directories, not on a host; oracle: without the call, the stubbed `systemctl` records a restart.
  Verified: landed with the merge of `encapsulate-the-sandbox-libraries`. The serving release is `$LAGRANGE_ROOT/deployed/current` (`/opt/<product>` by default); a host with no serving release skips the comparison. `host_gateway_test.exs` 4 passed; fault-injected: without the call the S3 test fails, the script switching and reporting `relaunched 2 of 2` (3/4 passed); restored.

## 3. On the shared host (operator)

- [ ] 3.1 After a product takes the pin, the operator deploys, runs the gateway step when activate names it, and deploys again, as design.md's Migration Plan says; verify `deploys.log` records the refused activate, `gateway-<id>`, and the cutover, and `host.status` reports the gateway `ok`.

## 4. Later

- [ ] 4.1 Make a field whose value differs from its default refuse at a reader that does not know it, with `{:error, {:unknown_fields, keys}}`, so a field never needs a version for safety; verify a v3 map with an unknown non-default field is refused by name.
- [ ] 4.2 Record frames from each released wire version under ex_sandbox's `test/fixtures/wire/<version>/` and decode them all on every run; verify a frame recorded at version 3 still decodes after a field is added.
- [ ] 4.3 Freeze each version's atom set in `Protocol` and check, as a property over generated sandboxes, that every encoded frame names only those atoms; verify an added atom in a request tuple fails it.
- [ ] 4.4 Drop version 2 from `Protocol.versions/0` and its normalization once `gateway_wire.tsv` holds no version 2 ref; verify S4 and S5 against the remaining rows.
- [ ] 4.5 Wrap a request's payload so an undecodable frame's reply still carries its id, and the caller gets `:bad_frame` instead of waiting for its timeout; verify a fixture frame with an unknown atom.
- [ ] 4.6 Fail a pin bump that leaves the outgoing ex_sandbox ref out of `gateway_wire.tsv`; verify a fixture bump without the row.
- [ ] 4.7 Print the running gateway's and the serving release's wire versions on the `gateway` line of `host.status`, and back off the client's reconnect after a version refusal; verify in `gateway_status_test.exs`.
- [ ] 4.8 In ex_sandbox, mark a wire sandbox with a dedicated key instead of `"v"`, since `Wire.inbound/1` reads any map with a `"v"` key in a top-level tuple element as a sandbox; verify a reply tuple holding a non-sandbox map with `"v"` passes through unchanged.
