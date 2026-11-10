## Why

The owner wants RESHER on the dev server `130.17.17.61`, the machine that runs the Lagrange loop, as the second Lagrange product there: its own loop, held until the orchestrator starts it, and an automatic deploy of its stable base to that machine, isolated from the Lagrange loop.

Most of it already exists. A product's loop on a loop host is one `lagrange_loop_repos` row under the one loop owner, and its `watch` key decides whether the unit runs (`deployment/FR-264`). The loop deploys a stable base to an inventory host through `mix host.deploy` when the product's loop config names `staging: [host:]` (`coding-loop/FR-045`), and a failed cutover or smoke keeps or restores the previous release (`deployment/FR-026`, `coding-loop/FR-046`). A served product gets its own accounts, database, ports, release slice and host-generated secrets from the `accounts`, `databases` and `platform` roles as a tenant of a host repository (`host-owns-the-machine`).

What is missing is one machine doing both. A loop host serves no tenant: `LagrangeHost.Inventory` refuses `lagrange_tenants` on a `kind: :loop_host` declaration (`deployment/FR-247`), so the dev server cannot be RESHER's deploy target. Two plays on one machine also collide today: the loop play removes every AppArmor profile attaching `/usr/bin/bwrap` other than its own, and a second `bwrap` profile file beside it, which the host play would write for the tenant, declares the same profile name, and the host's loop group is named `resher`, the name the `accounts` role gives RESHER's serving account, which would put the served release in the group that writes the git mirrors.

## What Changes

- **A loop host serves the tenants its host repository lists** (`deployment/FR-296`). A `kind: :loop_host` declaration that sets `lagrange_tenants` runs the host play and then the loop play on the same machine, instead of refusing. `lagrange_host` stays refused there. The machine keeps one bwrap profile file, the loop's: the host play writes none of its own there.
- **The loop group is no tenant's account** (`deployment/FR-297`). A loop host whose `lagrange_loop_group` equals a listed tenant's serving, build or cutover account name is refused before any command, naming the group and the tenant, so a served release never joins the group that writes the mirrors.
- **A host's declaration lists extra inbound rules** (`deployment/FR-298`). The `firewall` role renders each `lagrange_firewall_inbound` row (port, `tcp` or `udp`, optional source address or CIDR, comment) after the SSH row, and a malformed row fails the play, so the dev server keeps its owner-only RDP rule when the role replaces `ufw`.
- **A loop repository row sets its loop unit's environment** (`deployment/FR-301`). A row's `env` map reaches that repository's loop unit through an owner-only env file and a unit drop-in, so RESHER's loop gets its own push switch, test partition and socket-auth database URL beside Lagrange's; a variable named like a credential or a URL with a password is refused before any command.
- **A loop repository row fetches named urls from a mirror** (`deployment/FR-302`). A row's `git_insteadof` urls resolve, for the loop owner and the pool, to the mirror of the repository each names, so RESHER's dependency on `https://github.com/GravitinoUp/lagrange.git` fetches `/srv/git/lagrange.git`; a url naming no row or holding a password is refused before any command.
- **RESHER's rows are data.** The held loop is a `resher` row in the dev server's `lagrange_loop_repos` with `watch: false`; the deploy is `staging: [host: "dev-server"]` in RESHER's loop config once RESHER is a Lagrange product. No role names RESHER.

## Non-Goals

- A new deploy mechanism, a push-triggered build or a deploy unit: the loop's `staging:` deploy is the one path (`coding-loop/FR-045`).
- A second loop account per product: one loop owner runs every product loop on a host (`deployment/FR-264`). See design, open question Q1.
- A loop's CPU, memory and disk share per tenant: `budget-each-loops-machine-share` (`deployment/FR-241` to `FR-243`). The owner's `app.slice` and `prepush.slice` ceilings: `give-the-main-proof-priority-on-a-loop-host` (`deployment/FR-294`).
- RESHER's move onto Lagrange (its changes 151 and 166).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-296`, `deployment/FR-297`, `deployment/FR-298`, `deployment/FR-301` and `deployment/FR-302`.

## Consumers

- RESHER: `docs/agents/dev-server.md` describes the dev server by hand. Once 151 makes RESHER a Lagrange product, its `ops/host.exs` names the dev server and its `.gatehouse.exs` loop section sets `staging: [host: "dev-server"]`, so the loop deploys its stable base there.
- The dev server's host repository: its `loop.yml` holds the held `resher` loop row today, then the loop group `loopers` and the `resher` tenant row, and the machine is listed under `platform` beside `loop`.

Cost: one more play list in `LagrangeHost.Inventory.plays/2`, one group check beside the loop rows check, one bwrap-product default in `confinement`, one inbound row list in the `firewall` role, one env file and drop-in per loop repository row with an env check, one git rewrite file the loop accounts include, six package tests.
Escape hatch: a loop host without `lagrange_tenants` converges exactly as before, and a product can stay on a machine of its own.

## Impact

- `packages/lagrange_host`: `LagrangeHost.Inventory.plays/2` and its loop rows check, `LagrangeHost.Playbook` (both plays in one `site.yml` for a loop host with tenants), the `confinement` role's AppArmor tasks (one bwrap profile file on a loop host), the `firewall` role's `lagrange_firewall_inbound` rows, `LagrangeHost.LoopRows` and the `loop_host` role's per-repository env (`repo_env.yml`) and git url rewrites (`git_insteadof.yml`).
- Tests under `packages/lagrange_host/test`: `host_plays_test.exs`, `host_declaration_test.exs`, `apparmor_foreign_test.exs`, `firewall_inbound_test.exs`, `loop_repo_env_test.exs`, `loop_git_insteadof_test.exs`.
- The dev server's host repository: the held `resher` loop row (now), then the loop group rename and the `resher` tenant row (after this change and RESHER 151).
- RESHER: `ops/host.exs` naming the dev server, and `staging:` in its `.gatehouse.exs` loop section (RESHER 151 and 166).

## Assumptions

- `host-owns-the-machine` lands its tenant rows, allocation and ledger first; a tenant on the loop host takes its ports and subordinate ids from that allocation.
- The dev server's firewall is hand-made `ufw` today, with an RDP rule for the owner's address (RESHER `docs/agents/dev-server.md`). The host play's `firewall` role writes `/etc/nftables.conf`, so that rule moves into the declaration's `lagrange_firewall_inbound` before the first converge with a tenant (`deployment/FR-298`, design D3).
