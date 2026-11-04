## Context

See proposal.md, Why. The facts the design rests on, read in ex_sandbox at 1bd29983 (the `sandbox-gateway` tip and Lagrange's pin) and in Lagrange at ea550ce8:

- `ExSandbox.Gateway.Protocol` speaks versions 1 and 2 (`protocol.ex:12`). `decode/1` (`:65`) is `binary_to_term(binary, [:safe])` on both sides. From version 2 a reply's result is `opaque/1`, a nested binary decoded without `:safe`, so new atoms in a result already reach the client. Requests carry no such wrapper.
- `ExSandbox.Mechanism.Gateway` sends every sandbox as the raw struct inside the request tuple (`{:start, sandbox}` and the rest). Its `hello` offers `Protocol.versions()` (`mechanism/gateway.ex:217`). A refused `hello` is logged and the client reconnects every 500 ms (`:29`, `:274`); a request made meanwhile waits `connect_wait_ms` and answers `{:error, :host_unreachable}`.
- `ExSandbox.Gateway.Server` answers an undecodable frame with `{:reply, nil, {:error, :bad_frame}}` (`server.ex:151`). The client pairs replies by id, so the caller of that request never gets the reply and waits for its own timeout. `hello` already refuses an offer it shares no version with, as `{:error, {:unsupported_versions, [2, 1]}}` (`:167`). `run/3` turns a raise into `{:gateway_raised, message}` (`:207`).
- `ExSandbox.Mechanism.Beam` reads `sandbox.listed` (`beam.ex:150`, `:478`). An old client's struct has no `:listed` key, which is the `KeyError`.
- `release.sh build` calls `build_gateway` (`release.sh:170`), which builds `ex_sandbox_gateway` from `deps/ex_sandbox` into `$GATEWAY_ROOT/<version>-<ref12>` once per ref and smoke-tests it. `activate` probes a sandbox launch from the idle slot (`:379`, `:427`) through `<Product>.Release.probe_sandbox/0`, which goes through the gateway client when a socket is configured. Its failure message names the release, never the gateway.
- Axonn's `ops/host/deploy.sh --gateway` (root, under the deploy lock) points `$GATEWAY_ROOT/current` at the locked id, restarts `ex-sandbox-gateway.service`, probes, and disables the gateway on a failed probe. `gateway_pending` prints `gateway upgrade pending` after a deploy. Lagrange's own `priv/bin/deploy.sh` has no gateway step.
- Lagrange pinned ex_sandbox d09d6f46, then 08570ab4 (ex_sandbox `main`, no gateway mechanism), then 1bd29983. d09d6f46 is the last pin before `listed`.

## Goals / Non-Goals

**Goals:** adding a field to `%ExSandbox.Sandbox{}` needs no deploy ordering; a real version change fails with a named error at the first request and stops the cutover with a message naming the gateway step; the platform's test suite runs the cross-version pair before a pin ships.

**Non-Goals:** zero-downtime gateway upgrades; a version window wider than one; changing the frame encoding of anything but a sandbox.

## Decisions

### D1. The sandbox crosses as a string-keyed map, in wire version 3

A new `ExSandbox.Gateway.Wire` holds `to_wire/1` and `from_wire/1`. `to_wire/1` turns a struct into `%{"v" => 3, "id" => ..., "listed" => ..., ...}`, one string key per field. `context` is the one field that may hold any atom, so it travels as `Protocol.opaque/1`. `from_wire/1` takes the keys the reader's struct knows, ignores the rest, and builds the struct with `struct/2`, so a missing key takes the `defstruct` default. A missing `id`, `owner_ref` or `template_ref` returns `{:error, {:bad_sandbox, keys}}`. Every request tuple and every result that holds a sandbox (`provision`, `start`, `list_running`) converts at the client's `request/3` and at the server's `dispatch/3`. The request tuples keep their shape; their atoms are the protocol's own and change only with a version.

A field may be added without a new version when its default is what a peer without it does. `listed: true` qualifies, since an old gateway lists every sandbox. A field whose absence would change what a peer does takes a new version.

Alternatives rejected. Decoding requests without `:safe` would let a peer fill the atom table, and the `KeyError` would remain. JSON frames would change every frame for a problem one field caused, while `{packet, 4}` with the external term format already works. One struct module per version would copy the module at each field addition.

### D2. The client offers one version; the gateway speaks two

`Protocol.client_version/0` is 3, and `hello` offers `[3]` alone. `Protocol.versions/0` becomes `[3, 2]`. A version 2 request is a raw struct. The server rebuilds it with `struct(ExSandbox.Sandbox, Map.from_struct(sandbox))`, which fills `listed` and any later field at its default. A version 2 reply drops the keys a frozen `@v2_fields` list does not name, so an old client gets the struct it knows.

The client never offers 2. If it did, an old gateway would pick 2 and the client would have to send a struct without fields it set. `listed: false` dropped that way would let reconciliation destroy a browser sandbox, which `hosting/FR-001` forbids. A refused `hello` instead sets the client's state to `{:refused, gateway_versions}`. Every waiting and later request answers `{:error, {:gateway_version, %{client: 3, gateway: [2, 1]}}}` at once. One log line names both and the gateway step. The client keeps reconnecting, so a switched gateway is taken without a product restart.

The resulting order is gateway first, then product. A gateway at `[3, 2]` serves the old release in the serving slot, and the next deploy's release at 3.

### D3. The product refuses to cut over; the deploy does not switch the gateway

The cutover compares versions and refuses on a mismatch. Switching the gateway inside the product deploy when the version changes is rejected.

Switching inside the deploy breaks `deployment/FR-091` in three places. A gateway restart relaunches every running sandbox, so each product deploy with a wire change would bounce tenant work that today survives a deploy. The switch runs as root, while `activate` runs as the cutover account (`deployment/FR-021`). And a product rollback would then need a gateway rollback in the same step. The blue-green drain needs D2's two-version gateway anyway, because the old slot keeps serving through whichever gateway runs. With that gateway in place, a refusal only happens when the operator skipped one step, and the message names the step.

Mechanism. `cmd_build` writes `GATEWAY_WIRE` into the release from `bin/<release> eval 'IO.puts(ExSandbox.Gateway.Protocol.client_version())'`, before the digest is taken, and skips it for a release without ex_sandbox. `build_gateway` writes `GATEWAY_WIRE` into the gateway release from its own `eval` of `Protocol.versions/0`, beside the smoke test. `gateway.sh` gains `gateway_wire DIR`, which prints a release's recorded versions or `2 1` when none is recorded, and `gateway_compatible CLIENT_DIR GATEWAY_DIR`. `cmd_activate` and `cmd_rollback` call `gateway_compatible` on the target release and `$GATEWAY_ROOT/current` when `ex-sandbox-gateway.service` is active, before any slot starts, and `die` with the versions and the step otherwise. The step is named as `ops/host/deploy.sh --gateway` until `keep-one-copy-of-the-tooling` gives `host.deploy` a gateway hook. Axonn's `--gateway` calls `gateway_compatible` on `deployed/current` and the locked gateway before it restarts.

The existing sandbox probe stays. It would catch a mismatch too, after a timeout and with a message about the release. The version check comes first and is cheap.

### D4. The cross-version test runs real code from both refs

`gateway_wire_versions_test.exs` in `lagrange_hosting` starts a `:peer` node over `connection: :standard_io`, with the previous ref's compiled ex_sandbox on its code path. A helper builds that once per ref into `_build/gateway_wire/<ref>/`. It fetches the ref from FoundryStack/ex_sandbox into a scratch checkout and runs `mix compile` there in its own OS process, with `MIX_DEPS_PATH` at Lagrange's deps for `telemetry`. A recording mechanism is compiled in the test VM and loaded into the peer with `:code.load_binary/3`. It depends on no ex_sandbox version. Each direction starts a `Server` on one side over a socket in a tmp dir and drives the `Mechanism.Gateway` client from the other, through `:peer.call/4`. The refs come from `ops/baselines/gateway_wire.tsv`, one row per ref with an owner and a reason. The test is tagged `:gateway_wire` and runs as a `prepush` step, so it costs nothing while iterating and runs once per push.

`gateway_wire_test.exs` covers S1 to S3 in one VM, against `Wire.from_wire/1`, a `Server` with the recording mechanism, and a stub gateway that answers `hello` as version 2 does.

Golden frames recorded per version wait for task 4.2. They prove old-encoded frames against the new decoder, not new frames against old code, so they would not have caught the `bad_frame` half. Testing in each product is rejected, because products do not test the platform's libraries.

### Enforcement

`hosting/FR-002` by `Wire.from_wire/1` at both ends of the socket, the client's single-version offer, and the prepush `gateway_wire` step. `deployment/FR-222` by `gateway_compatible` in `activate`, `rollback` and the gateway step.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Protocol.negotiate/1` and the `hello` verb | Reused. The version list and the refusal already exist; the client's offer and the refusal's handling change. |
| `Protocol.opaque/1` | Reused for `context`, the one field with free atoms. |
| `Protocol.decode/1` with `[:safe]` | Kept. D1 makes it safe to keep. |
| `release.sh` `build_gateway` and `smoke_gateway` | Reused. The version is read beside the smoke test from the same release. |
| `gateway.sh` `gateway_id` | Reused. The new functions sit beside it, sourced by `release.sh` and Axonn's `deploy.sh`. |
| `<Product>.Release.probe_sandbox/0` and `release.sh` `probe_sandbox` | Not adopted as the check. It is per product, waits for a timeout, and names the release. It stays as the launch probe. |
| `deploy.sh` `gateway_pending` | Unchanged. It already names the step after a deploy. |
| `release_probe_test.exs`, `release_script_test.exs` fixtures | Reused by `release_gateway_wire_test.exs` for a fake gateway root and slot layout. |
| OTP `:peer` | Adopted for D4. No package in Lagrange starts a peer today. |
| `ops/baselines/git_pins.tsv` (`freeze-the-platform-foundations`) | Not reused. It records where a pin's ref lives; `gateway_wire.tsv` records which refs a host may still run. |

## Risks / Trade-offs

- [A new field with a non-default value is ignored by an older gateway at the same version] → D1's rule that such a field takes a new version; task 4.1 makes the reader refuse it by name.
- [The peer test fetches ex_sandbox over the network on a new ref] → built once per ref and cached; a fetch failure fails the step with the ref named, never passes it.
- [The gateway step's refusal lives in a product script] → task 2.4 hands Axonn the call; `keep-one-copy-of-the-tooling` moves it into the platform.
- [Version 2 normalization keeps raw-struct decoding alive one window longer] → task 4.4 removes it once the baseline table holds no version 2 ref.

## Migration Plan

1. ex_sandbox ships version 3 on a branch from `sandbox-gateway` at 1bd29983, and Lagrange pins it (tasks 1.2, 1.3).
2. A product takes the pin and deploys. The build writes both `GATEWAY_WIRE` files. Activate finds the running 1bd29983 gateway recording nothing, reads it as `2 1`, and stops with the step named. Nothing is switched.
3. The operator runs the gateway step. `gateway_compatible` reads the serving release as 2 and the new gateway as `3 2`, and the switch goes ahead. Sandboxes relaunch as `deployment/FR-091/S2` reports.
4. The operator deploys again. The release is already built; activate passes and cuts over.

Rollback. A product rollback to a version 2 release passes against a `[3, 2]` gateway. A gateway rollback to 1bd29983 refuses while a version 3 release serves, which is S3 doing its job; roll the product back first.

## Open Questions

- Whether the `gateway_wire` prepush step runs on every push or only when an ex_sandbox ref changed in the pushed range. Either meets the requirement; the cost decides.
