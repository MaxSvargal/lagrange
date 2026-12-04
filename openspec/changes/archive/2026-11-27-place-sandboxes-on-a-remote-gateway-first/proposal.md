## Why

The owner, 2026-11-21 (in chat, recorded in English): move sandboxes to the
second host and use the platform's own host only when that one is full.

A gateway-client sandbox is placed on the local gateway only today. Its
requests go through the one `ExSandbox.Mechanism.Gateway` client, which talks
to the local gateway's socket, so a placement on a remote gateway would be
recorded there and launched here
(`packages/lagrange_hosting/lib/lagrange/hosting/beam/placements.ex`,
`reserve/2`; `deps/ex_sandbox/lib/ex_sandbox/mechanism/gateway.ex`,
`request/3`). The `exec_via:` prefix that a remote
placement carries never worked (D2 findings of Axonn's archived
`add-a-second-sandbox-host`), and the gateway client ignores it. The
readings are in the design's Evidence.

## What Changes

- A gateway-client start reserves on an available remote gateway whose link
  has answered, the one with the most free memory, and on the local gateway
  only when no remote one has room. An eviction for it stops idle sandboxes
  on the remote gateway first, and on the local one only when that freed no
  room (`sandbox/FR-337`).
- One link per available remote gateway: a unix socket on the platform host
  bridged to `ssh <target> connect`, with an ex_sandbox gateway client of its
  own. A sandbox's requests go to the client of the gateway its active
  placement names (`Lagrange.Hosting.Beam.Links`). This needs an ex_sandbox
  client that routes (`request_on/4`, route and clients MFAs); with the
  pinned v1.12.2 no remote gateway takes a placement.
- A remote sandbox's service address names the gateway's link address in
  place of loopback, and the gateway role forwards the ephemeral port range
  from the link to loopback, for the platform's addresses only
  (`sandbox/FR-338`).
- An in-process `ExSandbox.Mechanism.Beam` sandbox is placed on the local
  gateway only. **BREAKING** for nothing in use: `context.exec_via` and
  `Remote.exec_via/1` are removed.
- The gateway role starts the user-level sandbox slice in the gateway
  account's user manager and reads its cgroup back.

## Capabilities

### New Capabilities

### Modified Capabilities

- `hosting`: `sandbox/FR-337`, `sandbox/FR-338`.

## Impact

`packages/lagrange_hosting`: `Beam.Placements`, `Beam.Eviction`, `Beam.Links`
and `Beam.Link` (new), `Beam.Admission`, `Beam.Remote`, `Lifecycle`,
`Publish.Candidate`, `Extension`; the `gateway` role. ex_sandbox: a local
branch `route-requests-to-several-gateways` (not pushed). Products: the
ex_sandbox pin, and the host steps of tasks 4.

## Consumers

- Axonn and Reelsberry: their gateway-client sandboxes go to a remote
  gateway first once the ex_sandbox pin carries routing (task 3.3) and the
  host parts of task 4 are in place; no product code changes.
- `ExSandbox.Mechanism.Gateway` callers: `request/3` keeps its meaning; a
  sandbox's requests follow the `:gateway_client` route.
