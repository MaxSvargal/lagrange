## Context

See proposal.md, Why. The gateway's footprint in `lagrange_host` today:

- `priv/bin/gateway.sh`: `GATEWAY_ROOT`, `GATEWAY_UNIT`, `gateway_id`, `gateway_wire`, `gateway_compatible`.
- `priv/bin/gateway-switch.sh`: the switch `mix host.gateway` runs.
- `priv/bin/release.sh`: `build_gateway` (copies `deps/ex_sandbox`, `mix release ex_sandbox_gateway`), `smoke_gateway`, `record_wire` (also writes the product release's `GATEWAY_WIRE`), and `gateway_serves`, which refuses `activate` and `rollback` while the running gateway shares no wire version with the release.
- `LagrangeHost.host_command/2` (`:gateway`), `Mix.Tasks.Host.Gateway`, `LagrangeHost.Logs.units/1` (`ex-sandbox-gateway.service`), `LagrangeHost.Report` (`next("fail", "gateway", …)`).
- Already generic: `lagrange-status` reads `lagrange_gateway_unit`, and hosting's manifest sets it and `lagrange_descriptor_units`.

`deploy-every-product-with-the-framework-scripts` adds `deploy: [before_cutover: …]` and the gateway upgrade as hosting's step. This change depends on it and lands on the same branch after it, so the interim `LAGRANGE_HOST_BIN` seam never reaches `main`.

## Goals / Non-Goals

**Goals:** every gateway line above lives in `lagrange_hosting`; `lagrange_host` gets three generic points (`after_build`, `commands`, units from manifests) and nothing else.

**Non-Goals:** a plugin API in Elixir for host steps; steps stay scripts declared as data, because the host half runs before any product code is trusted to boot.

## Decisions

### D1. Phases are fixed names, run by `deploy.sh`

`after_build` (build account, cwd the checkout, `LAGRANGE_RELEASE_DIR` the built release) and `before_cutover` (root, under the held lock). `deploy.sh` loops over `LAGRANGE_DEPLOY_STEPS` per phase; `release.sh` calls no step. A third phase is added only when a step needs one.

Alternative: `release.sh build` runs `after_build` itself. Rejected: `release.sh` runs as one account per verb, and keeping all step dispatch in `deploy.sh` leaves one loop to test.

### D2. The product release's `GATEWAY_WIRE` is written by hosting's `after_build` step

`record_wire` moves whole. The step writes `GATEWAY_WIRE` into the built product release and builds the gateway release when the gateway root lacks it. `before_cutover` (`gateway-upgrade.sh`) reads both, as `gateway_serves` did.

The file lands after `release.sh build` printed the digest, so `deploy.sh` recomputes the digest (`release.sh digest`) when any `after_build` step ran, and that digest is the one it prints and seals. `gateway-switch.sh` finds `deploy-lock.sh` and `accounts.sh` in `lagrange_host/priv/bin` beside the package in the framework checkout, so no step or command needs `LAGRANGE_HOST_BIN`.

### D3. `gateway_serves` is replaced by the `before_cutover` step on activate and rollback

`deploy.sh --rollback` runs `before_cutover` steps for the release it switches to (`deployment/FR-273`), so the refusal on rollback stays. A product that ships its own `ops/host/deploy.sh` and calls `release.sh activate` directly loses the refusal; none does today (Axonn drops its script in `deploy-axonn-with-the-framework-scripts`).

### D4. `commands:` in the manifest; `mix host.gateway` is an alias

`deploy: [commands: %{"gateway" => "priv/bin/gateway-switch.sh"}]`. `LagrangeHost.Playbook` already reads the manifests in order; it returns the commands map and raises on a duplicate name. `mix host.run NAME` builds the same ssh line `host_command(:gateway)` builds today, from the declared path inside `/opt/<product>/build`. `mix host.gateway` calls `host.run gateway` so docs, reports and muscle memory keep working.

Alternative: hosting ships `Mix.Tasks.Host.Gateway` itself. Rejected: hosting is a runtime package with no dependency on `lagrange_host`, and a task there would pull the host toolkit into every release.

### D5. The no-package test greps by a list

`host_names_no_package_test.exs` runs `git grep -n -i -E 'ex_sandbox|ex-sandbox|gateway'` over `packages/lagrange_host/lib` and `priv/bin`, with an allow-list of the generic words (`lagrange-status`'s `gateway` item and the `Report` next-command rule read the unit name from settings). Reaching zero allow-list rows is not a goal; each row names why it stays.

### Reuse record

- `deployment/FR-273`'s step loop and lock re-entry: reused for `after_build`.
- `LagrangeHost.Playbook`'s manifest order: reused for `commands:` and units.
- `lagrange_descriptor_units`: already set by hosting; reused for `Logs.units/1`.
- Moved tests: `host_gateway_test.exs`, `release_gateway_wire_test.exs`, the gateway half of `release_build_test.exs`, `sandbox_launch_test.exs` where it drives the switch.

### Enforcement

- `FR-274` by `deploy_steps_test.exs` with stub step scripts; `FR-275` by `host_run_test.exs` (dry-run lines); `FR-276/S1` by a `Logs.units/1` test over fixture manifests, `S2` by D5's test.
- The moved behaviour keeps its scenario links; only their test paths change, to `packages/lagrange_hosting/test`.

## Risks / Trade-offs

- [Moved shell tests need `lagrange_host`'s test helpers] → hosting's suite gains a test-only path dependency on `lagrange_host` (`only: :test`), as `lagrange_test_kit` is used today.
- [A product pinned to an older Lagrange with this host checkout] → the steps travel with the framework checkout the push seeds, so a deploy always runs the steps of the revision it builds.

## Migration Plan

1. Land after `deploy-every-product-with-the-framework-scripts`, on the same branch.
2. Products take the pin; nothing to change.
3. Rollback: re-pin the previous Lagrange commit.
