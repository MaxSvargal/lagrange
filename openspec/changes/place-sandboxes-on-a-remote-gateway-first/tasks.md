## 1. Owner decision

- [x] 1.1 {no-behavior: a recorded owner decision} Owner decision 2026-11-21 (in chat, given in Russian, recorded in English): move the sandboxes to the server loop@217.194.148.240 and use the current host only when that one is full. Approved by the orchestrator under standing items 13 and 17; row in `~/.claude/orchestrator/decisions.tsv`.
  Verify: the owner's words and the decisions.tsv row.
- [x] 1.2 {no-behavior: a recorded owner decision} Owner answer 2026-11-21 in chat («Ок»), relayed by the orchestrator: the workspace reaches gw1 as an NFSv4 export of `/var/lib/<product>/tenants` over WireGuard, and the gateway release is installed on gw1 in this change despite its overlap with `lagrange-hosting-owns-its-gateway`. Recorded in design D5 and D6.
  Verify: the orchestrator's relay of the owner's answer.

## 2. Placement and eviction

- [x] 2.1 Reserve a gateway-client start in `:remote` then `:local`, evicting in the same order, and an in-process start in `:local` only, in `Lagrange.Hosting.Beam.Placements` (`scopes/1`, `reserve_or_evict/4`, `make_room/1`, `scoped/2`); add the `:remote` scope and a public `fits?/2` to `Lagrange.Hosting.Beam.Eviction`; remove `launch_via` and `Remote.exec_via/1`; oracle: `sandbox/FR-337/S1` to S3 in `packages/lagrange_hosting/test/lagrange/hosting/beam/pressure_eviction_test.exs`, S2 failing when local is evicted first.
  Verify: `pressure_eviction_test.exs` 18/18 green; the `lagrange_hosting` suite 682 tests green.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/beam/placements.ex -- the scope order reversed to `[:local, :remote]`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/beam/pressure_eviction_test.exs -- `sandbox/FR-337/S1` and both S2 tests red
- [x] 2.2 Keep a remote gateway out of `:remote` and `:any` until its link answered `hello`, and update the admission test that asserted `exec_via`; oracle: `packages/lagrange_hosting/test/lagrange/hosting/beam/gateway_admission_test.exs`.
  Verify: `gateway_admission_test.exs` 11/11 green.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/beam/placements.ex -- the `:remote` scope without the `Links.ready_ids/0` filter
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/beam/pressure_eviction_test.exs -- `sandbox/FR-337/S3` red

## 3. Links

- [x] 3.1 Add `Lagrange.Hosting.Beam.Link` (unix socket bridged to `ssh <target> connect`) and `Lagrange.Hosting.Beam.Links` (a link and a client per available remote gateway, the route and clients MFAs, readiness, `address/2`), started beside the gateway client in `Extension` and opened on admission; apply `Links.address/2` in `Lifecycle` and `Publish.Candidate`; oracle: `sandbox/FR-338/S1` in `packages/lagrange_hosting/test/lagrange/hosting/beam/links_test.exs`.
  Verify: `links_test.exs` 2/2 green. The bridge itself is not exercised by a test: it needs an ssh peer, verified on gw1 under 4.3.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/beam/links.ex -- `address/2` answering loopback for a remote placement
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/beam/links_test.exs -- `sandbox/FR-338/S1` red
- [x] 3.2 {no-behavior: in this repository; graded by the ex_sandbox routing test} ex_sandbox: route a sandbox's requests to the client its route names, context functions through the same client, `list_running/0` over every client; local branch `route-requests-to-several-gateways` in the ex_sandbox repository, not pushed; oracle: `test/gateway/routing_test.exs` there.
  Verify: ex_sandbox `mix test test/gateway/routing_test.exs test/gateway/gateway_test.exs` 15/15 green, `mix compile --warnings-as-errors` clean.
- [x] 3.3 {no-behavior: a dependency pin} Release ex_sandbox with 3.2 (the owner's push) and move the pins in Lagrange and the products. Verify: `Links.routing?/0` is true in the product's release.
  Verify: ex_sandbox v1.13.0 (b858472) released by the owner; Lagrange's three `mix.exs` pins and `mix.lock` moved to it; `Links.routing?/0` answers true under it; lagrange_hosting 682/682, lagrange_browser 41/41, lagrange_model_access 765/765 green. The products' pins are the orchestrator's, with the Lagrange pin.

## 4. Host parts

- [x] 4.1 {no-behavior: host wiring, graded by its read-back asserts at converge} Gateway role: start the user-level sandbox slice in the gateway account's user manager and read its cgroup back (`facilities.yml`); forward the sandboxes' service ports from the link to loopback for the platform's link addresses (`service_ports.yml`, tag `gateway_service_ports`). Verify: converge against gw1 with `--check` then for real, `nft list table ip <product>_gateway_service` shows the dnat.
  Verify: not converged; templates read by eye. The converge against gw1 is the orchestrator's (deploys are not this lane's).
- [ ] 4.2 The workspace and storage at the same path on the gateway host (D4): decide NFSv4 export from the platform host to the gateway's link address or another transport, align the gateway account's `subuid` start and count with the platform account's, and verify a hand-off's `chown` and `chmod 0770` on the mounted path as the gateway. Verify: a sandbox started on gw1 reads its workspace.
- [ ] 4.3 The ex_sandbox gateway release and its unit on the gateway host, as the gateway account under `unshare --map-auto --map-root-user`, installed and switched by the deploy's gateway step on every remote gateway (coordinate with `lagrange-hosting-owns-its-gateway`). Verify: `ssh <target> connect` from the platform account answers `hello`.
- [ ] 4.4 Product configuration: `Lagrange.Hosting.Credentials` `host_from_sandbox:` the platform's link address, and that address and the pgbouncer port in the sandboxes' egress allowlist. Verify: a sandbox on gw1 runs a migration.
