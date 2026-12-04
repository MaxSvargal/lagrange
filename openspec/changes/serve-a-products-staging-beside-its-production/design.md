## Context

See proposal.md, Why. This design reads the tree at `e0e5e1e19`. Each suspected gap was checked in the code; all five hold, and the check found three more.

| # | Gap | Evidence | Verdict |
|---|---|---|---|
| 1 | The hosting edge cannot serve two rows on one machine | `packages/lagrange_hosting/priv/ansible/edge/sandboxes.caddy.j2:6` listens on the fixed `127.0.0.1:4009`; `:18-20` is a catch-all `https://` site serving every host name; `packages/lagrange_hosting/priv/ansible/roles/roles.exs:36-41` marks the part `exclusive`, `catch_all`, `runtime_routes` and `ask_port 4009`; `packages/lagrange_host/lib/lagrange_host/edge.ex:116-120` requires `exclusive` for `catch_all` or `runtime_routes`, and `edge.ex:227-241` refuses a second row naming an exclusive part | confirmed |
| 2 | Deploy keys every path on the product, so one product cannot deploy as two instances | `packages/lagrange_host/priv/bin/deploy.sh:32-36` derives `/opt/$PRODUCT`, its build directory and `/etc/$PRODUCT/accounts.env` from `LAGRANGE_PRODUCT`; `packages/lagrange_host/lib/lagrange_host.ex:152` sets that to `config.release`; `packages/lagrange_host/lib/mix/tasks/host.deploy.ex:53-54` accepts only `--host` and `--no-start` | confirmed |
| 3 | No promotion of a tested release | no `host.promote` task under `packages/lagrange_host/lib/mix/tasks/`; the parts exist: `release.sh activate SHA DIGEST` seals and refuses a copy whose digest differs (`packages/lagrange_host/priv/bin/release.sh:7-15`, `:240-265`), `host.deploy` reports the `digest` item (`host.deploy.ex:32-33`), and `coding-loop/FR-045` records the digest in the staging tag | confirmed |
| 4 | No CPU, IO or memory ceiling separates two products' releases | `packages/lagrange_host/priv/ansible/roles/confinement/templates/product.slice.j2:1-6` sets no weight; `product.slice-20-memory.conf.j2:3-5` sets only `MemoryMin` and `MemoryLow`; the backup slice is the precedent for a low weight (`roles/backups/templates/product-backup.slice.j2:7-8`, `CPUWeight=20`, `IOWeight=20`) | confirmed |
| 5 | No environment label, and side effects follow the build, not the instance | no `LAGRANGE_ENVIRONMENT` or environment metadata in any package (`git grep`); the mailer boot check keys on the compile-time `Mix.env()` (`packages/lagrange_kernel/lib/lagrange/platform_kernel.ex:58-84`), so a prod build with a mail sink fails on staging; `noindex` exists only for the admin endpoint and the cold-start page (`packages/lagrange_admin_kit/lib/lagrange_admin_kit/endpoint.ex:118`, `packages/lagrange_hosting/lib/lagrange/hosting/web/cold_start.ex:458`) | confirmed |
| 6 | Runtime routes collide: both instances write under the release's name | `packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_client.ex:187-191` prefixes every route with `Lagrange.Config.product_slug()`, and `edge.ex:69-90` refuses a row whose name is not the release's when a registered part writes runtime routes | found |
| 7 | Accounts and secrets are named for `lagrange_product` | `packages/lagrange_host/priv/ansible/roles/accounts/defaults/main.yml:4-25`; correct per instance once `lagrange_product` is the row name and the release name is carried separately, which `release.sh:24-42` already does (`LAGRANGE_RELEASE` apart from `LAGRANGE_ROOT`) | found, small |
| 8 | The tenant-app reserved labels are a fixed list | `packages/lagrange_hosting/lib/lagrange/hosting/routing/changes/normalize_hostname.ex:21-25`; nothing keeps a production tenant app from taking `stage` under `axonn.io` when staging serves `*.stage.axonn.io` | found (coordinator addendum c) |

A row name holds no `-` (`packages/lagrange_host/lib/lagrange_host/allocation.ex:68-79`), so the staging row is `axonnstage`, not `axonn-stage`.

Related open changes, referenced instead of duplicated:

- `host-owns-the-machine` (in progress): tenant rows, allocation from the index, generated edge sites, runtime route namespaces (`deployment/FR-227` to `FR-237`). This change widens a row; it depends on that one.
- `deploy-a-stable-base-to-staging` (approved): the loop's staging deploy, the `staging-*` tag with the digest, rollback and hold (`coding-loop/FR-045`, `FR-046`). This change adds only `instance:` (`coding-loop/FR-308`) and the promotion that the tag's digest feeds; it depends on that one.
- `host-a-second-product-with-its-own-loop-and-deploy` (approved): a loop host serving tenants. Orthogonal: a staging row may live on a loop host through it.
- `pin-products-to-a-stable-release-tag` (approved): pins the framework a product builds with. Not this change's promotion, which ships a product release.
- `budget-each-loops-machine-share` and `give-the-main-proof-priority-on-a-loop-host`: slices for loops, not tenant rows. Nothing here duplicates them.

No open change covers instances, promotion or an environment label (`git grep` over `openspec/changes` for `promote`, `instance`, `noindex`, `basic auth`, `environment label`).

## Goals / Non-Goals

**Goals:** one product as two rows on one machine now, the same rows on two machines later with data changes only; production gets byte for byte the release staging ran.

**Non-Goals:** a release registry, image building, data copies into staging, and production deploys by the loop.

## Decisions

### D1. An instance is a tenant row; the row name is the instance, `release` is the code

A row gains two optional keys, `release` (default its name) and `environment` (`production` or `staging`, default `production`). Everything the host derives keeps deriving from the row name (`lagrange_product` in the roles), so accounts, paths, units, secrets, database, slice and backups are per instance with no role change beyond passing the release name where the release binary is named. The release learns its instance and environment from `LAGRANGE_INSTANCE` and `LAGRANGE_ENVIRONMENT` in its release env, written by the host from the row.

`Lagrange.Hosting.Routing.CaddyClient.prefix/0` reads `LAGRANGE_INSTANCE` through the hosting extension's config, falling back to the product slug, and `LagrangeHost.Edge.namespace/4` then accepts a row whose `release` names the product (gaps 6, 7).

Alternatives: an `instances:` list inside one product row (two kinds of rows, and the allocation would key ports by something other than the row); a suffix convention on the product name (the name already carries meaning in a dozen roles, and a convention is not checkable).

Moving staging to its own machine is moving its row between host repositories (`deployment/FR-334/S3`). Nothing in a package names a machine or a sibling row.

### D2. The edge: one site per row on its base domain, one catch-all row, one ask listener

The hosting part's `site` template stops being a catch-all. Each row naming the part renders `base, *.base` with on-demand TLS, routed to its own slots. A row that sets `catch_all: true` in its hosting edge settings also renders the `https://` site, imported last as today (`roles/platform/tasks/caddy_sites.yml:90`). `catch_all` moves from a part field to a row setting, checked at most once per machine, and `exclusive` goes from the hosting part (gap 1).

Caddy's on-demand permission is a global option, so the machine keeps one ask listener on the reserved `4009`. The part gains a `machine` template, rendered once with every row naming the part, holding that listener with one matcher per row on `{query.domain}` (the base or a name ending in `.base`) that proxies to the row's ask upstream, which is already allocation-derived (`port_base + 1`, `sandboxes.caddy.j2:8`); the catch-all row takes the rest, and with none the listener answers 403. The brief's alternative, an ask port per row, does not fit a global ask URL.

Runtime routes stay in `srv0`; per-instance prefixes (D1) keep the writers apart, which is what `deployment/FR-237` already relies on, so `runtime_routes` no longer needs `exclusive`.

### D3. Domains are row config; a separate registrable domain is the recommended layout

The recommended layout puts staging on its own registrable domain (`axonn-stage.io`, `*.axonn-stage.io`). It shares no cookie scope and no domain reputation with production and needs no reserved label; `deployment/FR-335/S2` shows that only the row's `base_domain` changes. A nested layout (`stage.axonn.io`) still works, and the converge warns about it (`deployment/FR-336`) rather than refusing it, since nothing a person does fails because of it.

The warning sees only rows on the same machine. After staging moves to its own machine, production's row keeps the sibling label through its own `reserved_labels` key (D7).

### D4. Session cookies are host-only with the `__Host-` prefix

A production session cookie never sets `Domain=.<base>`: with `Domain`, any subdomain (a tenant app, a nested staging) could read or overwrite it (cookie tossing). The `__Host-` prefix makes the browser enforce `Secure`, `Path=/` and no `Domain`. The admin kit already drops `:domain` (`endpoint.ex:36`) and forces `secure` (`:37`), but its key is `_<app>_admin_key` (`:33`); it becomes `__Host-<app>_admin_key`. Changing the name signs every operator out once. A product's own endpoint follows the same rule through the hosting usage rules; the framework cannot set it for the product's endpoint.

### D5. `--instance` on deploy, rollback and status

`mix host.deploy|rollback|status --instance NAME` sets `LAGRANGE_PRODUCT` to the row name and adds `LAGRANGE_RELEASE` for the release, instead of `config.release` (`lagrange_host.ex:152`). The workstation reads the rows from the host's ledger (`/etc/lagrange/host.json`, `host-owns-the-machine`) over the SSH session it already opens, refuses an unknown name, and refuses a `production` row under `GATEHOUSE_ACTOR` `agent` or `runner`. Without `--instance`, the row is the release's name, which is today's behaviour exactly.

### D6. `host.promote` reuses the seal and the cutover

`mix host.promote --from S --to T`:

1. Reads S's serving commit and digest with `host.status --instance S --json`.
2. On one machine, runs `deploy.sh --promote S SHA DIGEST` as root on the host. It copies `/opt/S/deployed/SHA` to `/opt/T/releases/SHA`, owned by T's build account, then runs `release.sh activate SHA DIGEST` as T's cutover account. `seal` re-digests the copy and refuses a mismatch (`release.sh:260-285`), and the slot switch and rollback are the existing ones (`deployment/FR-026`).
3. Across machines, the workstation relays a tar of the sealed directory from S's host to T's host over the two SSH sessions it already holds, with no trust between the machines; step 2's activate then runs on T's host.

The person gate is the actor check of D5 on `T`'s environment. The loop never calls promote.

The release must carry nothing instance-specific. The build reads no instance config (D1), and `deployment/FR-020` already requires the deployed tree to be the tested one.

### D7. Sibling labels join the reserved set at runtime

`NormalizeHostname` keeps its fixed list (`routing/FR-043`) and adds `Lagrange.Hosting` config `reserved_labels`, read at runtime from `LAGRANGE_RESERVED_LABELS`. The host writes it from the first labels of the other rows on the machine whose base domain sits under this row's, plus the row's own `reserved_labels`. The allocator walks past them. An explicit derived hostname with one is refused with a message naming the sibling instance, because two instances answering one name breaks tenant isolation.

The coordinator asked for a refusal at tenant creation. Automatic allocation stays a walk-past under the user rule and `routing/FR-043`, and only an explicit choice is refused.

### D8. Staging's slice yields

The confinement role adds `product.slice-30-instance.conf` for a non-production row: `CPUWeight=20`, `IOWeight=20` (the backup slice's values) and `MemoryHigh` from the row's `memory_high_mb`, defaulting to a quarter of `lagrange_platform_low_mb`'s budget. A production row gets no drop-in, so its slice is unchanged.

### D9. Environment label and side-effect guards read the runtime environment

- **Label.** At boot the kernel sets `:logger` primary metadata `environment`, the observability package adds the `deployment.environment.name` resource attribute, and an operator alert's payload names the environment.
- **Edge.** A non-production row's site sets `header X-Robots-Tag "noindex, nofollow"`. With `basic_auth: true` it wraps every route except the ask and serving paths in `basic_auth`. The password is a host-generated secret like `SECRET_KEY_BASE` (`accounts/defaults/main.yml:31`); its bcrypt hash goes into the row's caddy env file, and the repository holds neither.
- **Mail.** The mailer boot check reads `LAGRANGE_ENVIRONMENT` and no longer reads the compiled `Mix.env()`. It accepts the sink adapter (`Swoosh.Adapters.Local`) outside production.
- **Payments.** `lagrange_payments` adds a boot check that errors when `LagrangePayments.Key.mode/1` (`packages/lagrange_payments/lib/lagrange_payments/key.ex:14-19`) says `:live` outside production. A boot check failure stops the deploy before the switch, and the previous staging release keeps serving (`platform/FR-073`). Nobody is harmed by a refused staging deploy; a live key on staging could charge a real card.
- **Data.** Restores stay per row by D1: `<row>-restore` and its restic and rclone env files are named for the row, and owned by its accounts.

### Reuse record

| Candidate | Use |
|---|---|
| `LagrangeHost.Allocation.rows/1` | adopted: an instance is a row; ports, ids and connections come unchanged |
| `LagrangeHost.Edge` part checks | adopted and changed: `catch_all` per row, `machine` template, nesting warning |
| `release.sh activate` and `seal` | adopted: promotion is a copy plus the existing activate |
| `deploy.sh --host` root half and deploy lock | adopted: `--promote` is a second mode beside `--host` |
| `host.status --json` digest item | adopted: promote reads S's commit and digest from it |
| `coding-loop/FR-045` staging tag | adopted: it records the digest a person promotes |
| `LagrangePayments.Key.mode/1` | adopted for the live-key check |
| kernel `boot_checks` (`platform_kernel.ex:61`) | adopted: both guards are boot checks |
| `NormalizeHostname.reserved_labels/0` | adopted: one declaration plus runtime config |
| backup slice weights | adopted as the staging values |
| a container registry or release store | rejected: the sealed release directory with its digest is already the artifact |
| a second host repository per environment only | rejected as the only path: it cannot share a machine, but it stays the later layout |

### Enforcement

Each rule is a converge, deploy or boot check named in the specs, graded by the scenarios in `contract.yaml`. The person gate on production is the actor check, and the commit hooks already set the actor for agents and the runner.

## Risks / Trade-offs

- [A product puts instance config in `config/prod.exs`, so the staging-built release is wrong for production.] → The boot checks read only runtime env, `deployment/FR-020` keeps the tested tree, and the hosting usage rules state the rule. The first promotion is attended (task 6.1).
- [A runtime route of one row shadows another's host] → routes match exact custom hostnames in each row's namespace, and the catch-all stays last.
- [The nesting warning cannot see a sibling on another machine] → D3's layout avoids nesting, and D7's `reserved_labels` covers the moved case.
- [Renaming the admin cookie signs operators out once] → acceptable; stated in the upgrade notes.
- [pgBackRest is cluster-wide: a cluster restore affects both instances' databases] → as for any two tenants today (`host-two-products-on-one-machine`); staging's own restore uses its dumps.

## Migration Plan

1. The packages ship; a host repository with one row per product converges byte for byte as before (`deployment/FR-334/S2`).
2. Axonn's host repository adds the `axonnstage` row (`release: axonn`, `environment: staging`, staging domain, `basic_auth: true`) and the DNS. It converges, then runs `mix host.deploy --instance axonnstage`.
3. Axonn's loop config sets `staging: [host:, instance: "axonnstage"]`.
4. A person promotes with `mix host.promote --from axonnstage --to axonn`. Rollback is `mix host.rollback --instance axonn`.

## Open Questions

- Axonn's staging domain (`axonn-stage.io` recommended, `stage.axonn.io` possible). A person decides; only row data depends on it.
