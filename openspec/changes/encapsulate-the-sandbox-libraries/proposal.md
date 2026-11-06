## Why

Axonn names `ExSandbox` or `AshSandbox` in 8 `lib` files, 73 test files, 4 config files and 2 ops scripts; Reelsberry in 1 `lib` file, its `runtime.exs` and its `mix.exs`. Each is a product reaching past the platform into a library the platform wraps: a product probe launches sandboxes through a mechanism module, product tests define 22 mechanism doubles of their own and four product test files grade the library itself. A library change then lands in two products before it lands in the platform, and the platform's own test kit (`testing/FR-311`) sits unused by both.

## What Changes

- A Lagrange package declares the libraries it encapsulates. A product's `lib`, `test` and `config` name no module of such a library; a `precommit` step refuses one, naming the package to ask instead.
- `Lagrange.Hosting` and `Lagrange.ModelAccess.Cli.Launch` answer the questions the products asked the libraries directly: container runtime availability, the sandbox status type, the sentence for a refused allowlist, an allowlist parse, confining a host program, the rehearsal placeholder, and stacks named `beam`, `gateway` and `docker` instead of modules.
- The settings the products wrote under `:ex_sandbox` and `:ash_sandbox` become rows of the name table, read from `LAGRANGE_SANDBOX_*` and `SANDBOX_CREDENTIAL_KEY` and passed down by `Lagrange.Product.Runtime`.
- The sandbox launch probe becomes `Lagrange.Hosting.SandboxProbe`; the `builder_platform` probe unit calls it. **BREAKING** for the unit only: `<Product>.Release.probe_sandbox/0` is no longer called and a product deletes it at its next pin.
- The gateway upgrade step and the host capability report become `mix host.gateway` and `mix host.probe --capabilities`, so Axonn's `ops/host/deploy.sh --gateway` and `ops/host/probe.sh` can go.
- The platform test kit's double gains a sandbox builder, and the mapping in `design.md` says, for each product test, whether it stays on the kit, moves to the platform or the library, or goes as a duplicate.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: `platform/FR-132` (a product reaches an encapsulated library through the platform) and `platform/FR-133` (the platform answers what a product asked a sandbox library).
- `deployment`: `deployment/FR-232` (the sandbox launch probe is the platform's) and `deployment/FR-233` (the gateway step and the capability report ship with the platform).
- `testing`: `testing/FR-1030` (a product's tests take the sandbox from the kit).

## Non-Goals

- Editing Axonn or Reelsberry. They migrate in a later lane from the mapping in `design.md`.
- Moving the four library-grading test files into `ex_sandbox`. The mapping names them; the library's lane takes them.
- Renaming `SANDBOX_CREDENTIAL_KEY`. The host roles, the escrow and the boot check already own that name.
- A product's own static sandbox tuning (`workspace_slots`, timeouts, `templates`, the production slice). Those stay atoms under the library's key and name no module; the gate reads module positions.
- Deleting Axonn's `ops/host/deploy.sh --gateway` and `ops/host/probe.sh` here. They keep working until the product takes the tasks.
- The dependency restatement itself: `platform/FR-105` and its gate on `lane/upgrade-shared-pins` cover `mix.exs`.

## Impact

- `lagrange_hosting`: `Lagrange.Hosting` gains five functions and a type, `Lagrange.Hosting.Egress.parse/1`, `Lagrange.Hosting.Registry` resolves stack names, `Lagrange.Hosting.Extension.config_keys/0` gains the sandbox rows, `Lagrange.Hosting.SandboxProbe` is new, `Lagrange.Hosting.Test.Mechanism.sandbox/1` is new, the probe unit template changes, `mix.exs` declares `lagrange_encapsulates`.
- `lagrange_model_access`: `Lagrange.ModelAccess.Cli.Launch.confine/3`, the credential key row, `lagrange_encapsulates`.
- `lagrange_browser`: `lagrange_encapsulates`.
- `lagrange_gen`: `LagrangeGen.Encapsulated` and its `Gatehouse.Check`, a step in the base `.gatehouse.exs` and the install task.
- `lagrange_kernel`: `Lagrange.Product.Upgrade.gate_encapsulated/1`, the `UPGRADING.md` probe row.
- `lagrange_host`: `mix host.gateway`, `mix host.probe --capabilities`, `priv/bin/gateway-switch.sh`.
- Products at the next pin: delete the references per the mapping, regenerate the host playbook for the new variables, drop `probe_sandbox/0`, point their gateway and probe runbooks at the tasks.

Assumptions recorded against the clarification budget: the production slice and OOM numbers stay product config as atoms; the dev credential key moves from `config/dev.exs` to the developer's environment, since the row reads `SANDBOX_CREDENTIAL_KEY` in every env and the kit sets the test key; the XDG fallback for the gateway socket goes, the host playbook writes `LAGRANGE_SANDBOX_GATEWAY_SOCKET`.

## Consumers

- Axonn: `apps/axonn/lib/axonn/release.ex` (`probe_sandbox/0`), `apps/axonn/lib/axonn/studio/environments.ex`, `apps/axonn/lib/axonn/release/rehearsal_export.ex`.
  Cost: `Lagrange.Hosting.SandboxProbe`, five `Lagrange.Hosting` functions, the name-table rows, the gate.
  Escape hatch: a product that needs a library call the platform does not answer adds the function to the platform; the gate names the package to add it to.
- Reelsberry: `apps/reelsberry/lib/reelsberry/media/command.ex`.
  Cost: `Lagrange.ModelAccess.Cli.Launch.confine/3` and the credential key row.
  Escape hatch: the same.
