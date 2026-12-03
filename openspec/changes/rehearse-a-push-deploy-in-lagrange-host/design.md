## Context

Axonn at `0b9ecfdd9`, Lagrange at `e0e5e1e19`. The loop host holds no Axonn source, so the scenario's four files are committed under this change as `evidence/axonn-push-deploy/` (`molecule.yml`, `converge.yml`, `verify.yml`, `files/fixture.sql`, unchanged from `axonn@0b9ecfdd9:ops/ansible/molecule/push_deploy/`); task 1.2 starts from them. The package's scenarios: `backups`, `cohost`, `default`, `escrow`, `kernel_only`, `loop_host`, `loop_host_adopt`, `mise_pin`, `names`, `products`. None runs `deploy.sh` or `gateway-switch.sh`.

### Diff evidence

| Part | Axonn's `push_deploy` | Package | Wins |
|---|---|---|---|
| Driver | Lima VM over SSH (`LIMA_SSH_*`), unmanaged | Systemd containers for the other scenarios | Axonn's: the gateway's sandboxes need a real kernel |
| Accounts | Package's `accounts` role, plus Axonn's `ci` role for the deploy sudoers | `accounts` role creates build and cutover accounts and `cutover.sudoers.j2` | Package's accounts role alone; the `ci` dependency goes |
| Paths | `/opt/axonn/build`, `/tmp/axonn-push-deploy*.bundle`, `.../deps/lagrange/packages/lagrange_host/priv/bin/deploy.sh`, `.../lagrange_hosting/priv/bin/gateway-switch.sh` | Roles read the product's directory and accounts from `ops/host.exs` | Host-config variables; the `lagrange_hosting` path is stale once `encapsulate-the-sandbox-libraries` lands |
| Fixture | `fixture.sql` loaded via `Axonn.Release.with_repo` | none | Product hook (D2) |
| Checks | sealed release, ownership, locked gateway release, refusal on failing probe (`deployment/FR-091/S5`), first switch, relaunch, second deploy leaves gateway running (`deployment/FR-091/S1`), migration past fixture, disk room, memory budgets | none | Axonn's, moved whole |

## Goals / Non-Goals

**Goals:** one rehearsal of the push deploy, in the package that ships the scripts.

**Non-Goals:** a gate step; changes to the scripts.

## Decisions

### D1. The scenario reads paths from the host config

`LagrangeHost.Molecule.run/3` already loads `ops/host.exs`; it passes the product directory, build account and the dependency path of `lagrange_host` as extra vars. The scenario resolves `deploy.sh` and `gateway-switch.sh` under that dependency path. Rejected: templating a scenario per product, which is the copy this change removes.

### D2. One optional fixture hook

`ops/host.exs` may set `rehearsal: [fixture: "ops/ansible/rehearsal/fixture.sql", release: MyApp.Release]`. The verify step loads it through `release.with_repo/2`, which every generated release module has. Unset, the step prints `skipped: no rehearsal fixture`.

### D3. Enforcement

`test/push_deploy_scenario_test.exs` renders the scenario for two fixture products and asserts every path comes from their config and no line names a product (`testing/FR-1136/S2`). The run itself stays an operator rehearsal on a Lima VM.

### Reuse record

| Candidate | Verdict |
|---|---|
| `LagrangeHost.Molecule.scenario/3`, `run/3` | Adopted; product scenario still overrides |
| `accounts` role and `cutover.sudoers.j2` | Adopted in place of Axonn's `ci` role |
| `backups_scenario_render_test.exs` | Adopted as the pattern for the render test |

## Risks / Trade-offs

- [The package scenario drifts from Axonn's before Axonn deletes its copy] → Axonn task 3.1 runs both once and diffs the verify output.
- [Lima is not on every machine] → Same as today; the scenario names its prerequisites in its failure.

## Migration Plan

1. Move the scenario with D1's variables and D2's hook.
2. Axonn: set `rehearsal:` in `ops/host.exs`, rehearse with the package's scenario, then delete its `push_deploy/` except `fixture.sql`.
3. Reelsberry: rehearse once.
4. Rollback: Axonn restores its directory, which wins by name.
