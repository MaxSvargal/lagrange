## Context

See proposal.md, Why. The tree read is `server/main` at `fa7d157341`.

- A host's tenants are `lagrange_tenants` rows; `LagrangeHost.Allocation.rows/1` gives each its ports from its index alone (`allocation.ex`, slot `a` at `4000 + 200 * index`), so index 2 holds 4400 to 4405, the ports the hand-installed staging already uses.
- Everything a converge creates is keyed on `lagrange_product`: accounts (`roles/accounts/defaults/main.yml`), `/opt/<product>` and `/var/lib/<product>` (`roles/storage/defaults/main.yml`), the env file `/etc/<product>/<product>.env`, the database `<product>_prod` and roles `<product>_app*` (`roles/platform/defaults/main.yml:47-50`). The release binary is `lagrange_release_name`, already separate.
- `mix host.deploy` and friends key the same names on `config.release` (`LagrangeHost.workstation_script/3`, `host_command/2,3`, `deploy.sh:32-36`), and the live commit is `refs/deployed/<host>` (`LagrangeHost.Trunk.ref/1`).
- The route reconciler prefixes its routes with the product slug (`Lagrange.Hosting.Routing.CaddyClient.prefix/0`), and `LagrangeHost.Edge.namespace/4` refuses a row whose name is not the release's when a registered part writes runtime routes.
- `serve-a-products-staging-beside-its-production` (approved 2026-11-12, no task done) states the same idea as `deployment/FR-334` and `FR-337` with more around it. This change takes the part a staging needs now and leaves the rest there (Related changes).

What differs between the hand install (Axonn `ops/staging-temp/CLEANUP.md` at `afe2e9ef7`) and the standard instance:

| Artefact | Hand install | Standard for row `axonnstage` | Adoption |
|---|---|---|---|
| Account | `axonnstage` | `axonnstage` plus build and cutover accounts | kept, the role adds the others |
| Env file | `/etc/axonnstage/axonnstage.env` | same path | kept, secrets kept (FR-2044) |
| State | `/var/lib/axonnstage/{storage,snapshots,release-tmp}` | same root | kept |
| Release | `/opt/axonnstage/release`, `release.prev` | `/opt/axonnstage/{releases,deployed,current}` | first deploy builds anew; the old dirs are removed after it serves |
| Unit | `axonnstage.service` on 4400-4404 | `axonnstage@a`/`@b` on index 2's slots | the old unit is stopped and removed before the first deploy |
| Database | `axonn_staging`, role `axonnstage` | `axonnstage_prod`, roles `axonnstage_app*` | renamed, ownership reassigned |
| Caddy | site file plus 3 routes via the admin socket | the row's site file from the converge; runtime routes under `axonnstage-` | the hand site and routes are removed |
| Deploy | `/usr/local/sbin/axonnstage-deploy` and a sudoers file | `mix host.deploy --instance axonnstage` | both removed |

## Goals / Non-Goals

**Goals:** a second instance of a product converges, deploys, rolls back and reports through the same commands as production, with nothing shared but the box, the Postgres cluster and Caddy; Axonn's staging is that instance with its data kept.

**Non-Goals:** see proposal.md. No new key beyond `release:`, no environment value, no actor rule.

## Decisions

### D1. The instance is a tenant row, not a second inventory host

A row with `release: R` is an instance of the product whose release is R. The row already carries what an instance needs: a name with no `-` (accounts, paths, route prefix), an index (ports and subordinate ids) and domains (the site). One source of truth: nothing else declares an instance.

Alternative: a second inventory host entry with `lagrange_instance: staging` on production's `ansible_host`. Rejected: two inventory hosts for one machine run the machine-wide roles (base, firewall, Postgres, Caddy) twice per converge with two views of the same files, and the port base and domains would be declared a second time beside the allocation.

### D2. `--instance NAME` resolves the row from the product's inventory and swaps one name

`LagrangeHost` gains the instance resolution: read `lagrange_tenants` from the product's inventory (the reader `LagrangeHost.Inventory` already parses it), find NAME, refuse a missing row, a row with no `release:` or a row whose `release:` is not `config.release` (fail closed, before any ssh). The result is the config with an `instance` field. Every place that names per-instance things from `config.release` reads `config.instance` instead (default: the release, so production is unchanged): `workstation_script/3`'s `LAGRANGE_PRODUCT`, the `/opt/<x>/build` paths of `host_command/2,3`, and `Trunk.ref/2` (`refs/deployed/HOST.NAME`, a sibling of `refs/deployed/HOST` that git allows). `deploy.sh` gets `LAGRANGE_RELEASE=R` beside `LAGRANGE_PRODUCT=NAME`, which `release.sh` already reads apart from its root. The converge adds `-e lagrange_product=NAME -e lagrange_release_name=R -e lagrange_phx_host_default=<first domain>`; extra vars outrank the product's group vars, so its product vars that interpolate `{{ lagrange_product }}` follow the instance.

`--instance` names an instance row only; production is deployed without it, as today. So a loop or agent configured with `instance:` can never reach production through this switch.

Alternative: read the rows from the host's ledger over ssh (the older change's D5). Rejected for now: the product's inventory is the source the ledger is written from, it is readable in a `--dry-run` without a host, and a stale ledger would deploy to a row the inventory no longer has.

### D3. `LAGRANGE_INSTANCE` names the route prefix

The platform role's release env gains `LAGRANGE_INSTANCE={{ lagrange_product }}` for an instance row only, so production's env file is unchanged. `CaddyClient.prefix/0` reads it through the hosting extension's config and falls back to the product slug. `Edge.namespace/4` accepts a row whose `release` is the product's name.

### D4. Adoption: the standard keeps what exists, and refuses to start empty

The standard paths were checked against the hand install (table above): account, env file and state already match, so a converge keeps them; the generated-secrets step already refuses to regenerate an irreplaceable secret once the env file exists. The one place where data could be silently left behind is the database: a converge would create an empty `axonnstage_prod` and the release would start against it. The databases step of an instance converge therefore checks first: env file present and derived database absent stops the converge (FR-2044), naming the database and `psql -l`. Production rows skip the check, so their behaviour is unchanged.

The one-time adoption itself (rename the database, reassign ownership, stop and remove the hand unit, remove the hand site, routes, entrypoint and sudoers) is host work run once on Axonn's production host, by the steps in task 4.1. Remove over toggle: no `adopt:` key and no adoption command, since there is one hand install and nothing will make another.

### Reuse record

| Candidate | Use |
|---|---|
| `LagrangeHost.Allocation.rows/1` | adopted: ports, ids and routes of the instance row, unchanged |
| `LagrangeHost.Inventory` | adopted: reads `lagrange_tenants` for `--instance` |
| `release.sh` `LAGRANGE_RELEASE` apart from `LAGRANGE_ROOT` | adopted: the release name is already separate on the host |
| `lagrange_release_name` in the roles | adopted: the binary name, already separate from `lagrange_product` |
| generated-secrets irreplaceable rule | adopted: keeps the adopted env file's secrets |
| platform role per-tenant site files (`caddy_sites.yml`) | adopted: the instance row's site comes from the same template |
| `serve-a-products-staging-beside-its-production` D1, D5 | adopted in part: the row model and `--instance`; the ledger read and the `environment` key are not taken |
| Axonn `axonnstage-deploy` entrypoint | rejected: a second deploy path; the standard deploy replaces it |
| a second inventory host per instance | rejected: D1 |

### Enforcement

Each rule is a refusal in `LagrangeHost` before any host command, or a converge assertion, graded by the scenarios in `contract.yaml` under `--dry-run` and a fixture inventory.

## Risks / Trade-offs

- [The product's group vars hard-code its name (Axonn's `product.yml`: `owner: axonn`, `/opt/axonn/prewarm`)] → those paths would point an instance at production's files. Task 4.1 rewrites them as `{{ lagrange_product }}` and checks `mix host.converge --instance axonnstage --check` names no `/opt/axonn` path before the real run.
- [A converge reloads Caddy from the Caddyfile, which drops runtime routes until each reconciler's next pass] → unchanged from a production converge today; staging's reconciler now runs (D3), so its routes come back the same way.
- [Staging shares the Postgres cluster and the machine's memory with production] → as Reelsberry does today; the slice weights of `deployment/FR-339` stay in the older change.
- [A failed first deploy of the adopted instance] → `deploy.sh` keeps the previous release serving; until the first standard release serves, the old `/opt/axonnstage/release` stays on disk and the hand unit can be restarted.

## Migration Plan

1. The packages ship; a product with no `release:` row converges and deploys byte for byte as before (`deployment/FR-2042/S2`).
2. Axonn adds the `axonnstage` row (index 2, `release: axonn`, `domains: [stage.axonn.io, gallery.stage.axonn.io, ...]`) and rewrites literal names in its product vars, then runs the adoption steps of task 4.1 and `mix host.converge --instance axonnstage`, then `mix host.deploy --instance axonnstage`.
3. Rollback: `mix host.rollback --instance axonnstage`; before the first standard deploy, restart the hand unit.

## Forward review

### Related changes

- `serve-a-products-staging-beside-its-production` (approved, 0 of 15 tasks): this change supersedes its `deployment/FR-334` row model (the `release` key part), `deployment/FR-337` and task 1.2's route prefix. Recommended amendment: that change depends on this one and drops FR-334's `release` key, FR-337 and tasks 1.2, 3.1, and keeps the edge per row, promotion, guards, slices and labels.
- `stage-each-landing` (draft, this lane): uses `--instance` for the loop's staging deploy.
- `host-owns-the-machine`: tenant rows and allocation, which this change builds on.
- `deploy-a-product-without-root`: the build and cutover accounts an instance gets by the same role.

### Options

One-way door: stored data. An instance's database and env file are named for its row; renaming a row later means renaming its database.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Tenant row with `release:` (chosen) | one key, one switch | rows up to index 15 per machine | low: production paths untouched | ~250 |
| Second inventory host per instance | an inventory key, roles taught to skip machine work | doubled converge time per instance | machine roles run twice | ~400 |
| Keep the hand install, document it | none | one script per product | a converge drops it; routes collide | 0 |

Switch if: a machine needs more than 16 rows, or staging moves to its own machine (then it is a row of that machine's inventory, no code change).

### Load and time budget

An instance converge costs what a production converge costs (same playbook). `--instance` resolution reads one YAML file locally, milliseconds.

### Complexity

O(rows) to find the row; today's size is 3 rows.

### Resource bounds

The instance holds its own slots' ports, `db_connections` (22) on the platform cluster and its own slice; nothing new is started by the tooling itself.

### Recursion and re-entry

`deploy.sh --push` converges its push tags through `mix host.converge`; it passes `--instance` along, so the inner converge acts on the same row.

### Failure and degraded mode

A refused `--instance` fails before any host command. A failed staging deploy leaves its previous release serving and production untouched. The adoption refusal stops the converge with the database name to fix.

### Security and tenancy

The instance gets its own accounts, env file (0640 to its accounts), database and roles; no secret is shared with production. Its reconciler writes only its own prefix.

### Public interface

New: the row key `release:`, the switch `--instance` on four tasks, `LAGRANGE_INSTANCE` in an instance's env, the ref `refs/deployed/HOST.NAME`. Unchanged: every command without the switch.

### Observability

`mix host.status --instance NAME` reports the instance's serving commit and digest, as for production.

### Second and third step

`stage-each-landing` deploys the instance after each landing; the older change adds promotion and the per-row ask listener on top of the same row.

### Grounding

`packages/lagrange_host/lib/lagrange_host/allocation.ex`, `lib/lagrange_host.ex` (`workstation_script/3`, `host_command/2,3`), `lib/lagrange_host/trunk.ex:14`, `lib/lagrange_host/edge.ex:66-90`, `priv/bin/deploy.sh:32-36`, `priv/ansible/roles/platform/defaults/main.yml:47-50`, `packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_client.ex:191`; Axonn `ops/staging-temp/CLEANUP.md` and `ops/ansible/inventory/group_vars/all/products.yml`.

## Answers to the draft's open questions (orchestrator, 2026-12-06)

The owner accepted every proposal and spec on 2026-12-06 (translated): "Yes, I accept all the proposals and specs, implement them." The answers below follow from that line and from the owner's words quoted in the proposal.

1. `serve-a-products-staging-beside-its-production` is amended to depend on these two changes: FR-334's `release` key, FR-337 and FR-308 are dropped there. The amendment goes through its own draft; it does not hold this change.
2. FR-2062 stays as written. A landing waits for no `prepush` ("Prepush is an asynchronous process"), so the lander's finish gate and `lagrange.land --batch` drop it, and the remote proof of FR-682 goes with it.
3. `block-the-next-landing-on-a-red-full-run` is narrowed to production: a red full run holds the production deploy and opens a fix item; it never blocks a landing or a staging deploy. The narrowing goes through its own draft.
4. The domain is the one serving today, `stage.axonn.io` (with `frames-<zeros>.stage.axonn.io` and `gallery.stage.axonn.io`), kept as row data.
