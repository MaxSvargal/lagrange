## Context

See proposal.md, Why. The gateway's host side is `lagrange_hosting`'s deploy steps (`deployment/FR-273`, `FR-274`) and its `gateway` command (`deployment/FR-275`). The local gateway unit and its release root come from the `sandbox_confinement` role (`tasks/gateway.yml`); the `gateway` role provisions a separate gateway host and holds nothing of the platform (`deployment/FR-032`).

## Decisions

### D1. The switch stays a deploy hook; the decision is Elixir it calls

The switch must run on the host, under the deploy lock, after the build and on a rollback, and it restarts the unit, probes a launch and writes the deploy outcome. `mix host.converge` runs Ansible from the operator's checkout, outside that lock and not inside a deploy, so delegating the link flip to a role would add an Ansible run to every cutover and leave the probe and outcome in the hook anyway. The `gateway` role is the remote gateway host's, not this unit's.

What is decision rather than host action moves to `priv/bin/gateway-plan.exs`, run with the host toolchain's `elixir` (`/usr/local/bin`, linked by the `toolchain` role, and already used by `gateway-build.sh`). It ships beside the scripts, so a rollback to a release built before this change still has it. Its verbs: `id`, `target`, `wire`, `compatible`, `plan`.

Alternative: a module in `lagrange_hosting/lib` run from the release's ebin. Rejected: a release built before the change has no such module, so a rollback to it would fail its step.

### D2. The mismatch is a status item, not a drift finding

The drift role compares the host with its roles in check mode, and no role declares which gateway release runs: a deploy decides that. So `lagrange-status`'s `gateway` item, the reader `mix host.status` and `mix host.probe` already use, compares `readlink <gateway root>/current` with the serving release's `GATEWAY_ID` and fails on a difference. `lagrange_host` learns the root from hosting's manifest var `lagrange_gateway_root`, so it still names no package (`deployment/FR-276`).

### D3. Batches belong to boot recovery

A gateway restart loses every sandbox it ran; the new gateway's `hello` runs `BootRecovery`, which queued every owed start at once. Only the platform knows the rows, so the batching lives there and covers a crash restart and a platform boot as well as a switch. Every lost row is marked `starting` first, so the edge stops dialing dead ports and a visitor's request still starts its own sandbox through the cold-start job's uniqueness. A start that fails to queue goes out with the next batch, and one never queued is marked `failed` for the host-failure relaunch, so no row stays `starting` with no job. The gateway client runs `on_hello` in its own task; a registered name keeps one pass at a time, and a `hello` during a pass asks it for one more. The switch waits until the platform's database reads no sandbox `starting` and the scope count is back, at most ceil(N/3)×120+60 seconds for N sandboxes (`LAGRANGE_RELAUNCH_WINDOW` overrides it).

### D4. The locked gateway is recorded per release

`gateway-switch.sh` took the build checkout's lock, which on a rollback names the newer release's gateway. The after_build step now writes `GATEWAY_ID` into the release, and a checkout that names no gateway release, or a gateway release that does not build, stops the build naming why. `target` reads only the release: a release built before the change records none, so a rollback to it keeps the running gateway when that speaks its wire and refuses otherwise.

### D5. A failed switch puts the previous gateway back

Every check runs before `current` moves: the locked gateway must speak the wire of both the serving release and the release about to serve. Once it has moved, an error trap points `current` back at the previous gateway release and restarts it when it ran, so `gateway-upgrade.sh` can stop the cutover with the serving release still served. A failed probe takes the same path: the previous gateway is restarted and probed, and the switch is refused. Only when no previous gateway ran, or it fails its probe too, is the unit stopped and disabled so the platform launches sandboxes itself (`deployment/FR-091/S5`, modified).

## Risks / Trade-offs

- A cutover between releases that lock different gateways now always restarts the gateway, and the sandboxes come back over several batches. That is the point of the change; the batches bound the load.
- `plan` runs `LAGRANGE_ELIXIR`, else the `elixir` on PATH, else `/usr/local/bin/elixir`. The deploy runs the build step under the pinned toolchain, so the PATH one is found on a product host, where the `toolchain` role links nothing (the first Axonn deploy on 2026-11-23 failed on the bare path); a host with none fails the step naming the path, and the cutover stops with the serving release untouched. The `before_cutover` step runs as root with no toolchain on PATH (the second deploy on 2026-11-23 failed there), so when that elixir is missing and `LAGRANGE_BUILD_USER` is named, in the environment or `LAGRANGE_ACCOUNTS_ENV`, `plan` runs as the build account through `LAGRANGE_AS`, the way the build step does.
- The relaunch wait reads `hosting_records` through `psql` as `postgres`; a host where that read fails falls back to the scope count alone.
