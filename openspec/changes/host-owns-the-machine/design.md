## Context

See proposal.md for why. The current shape is `host-two-products-on-one-machine` at Lagrange `f5c3f40f`: `roles.exs` derives `lagrange_host_guest` from `lagrange_host_owner is defined`, each mixed role's `main.yml` branches on it, `platform/defaults/main.yml` builds `lagrange_host_products`, `lagrange_caddy_served` and `lagrange_product_slices` from `lagrange_products` plus `lagrange_host_guests`, `confinement/tasks/guests.yml` and `accounts/tasks/guest_accounts.yml` provision guests from the owner's rows, `platform/filter_plugins/host_ledger.py` computes the ledger rows and the refusal, `caddy_sites.yml` copies each row's `caddy_site` file, `caddy.env.j2` derives the edge upstreams from `lagrange_default_slot_table`, and `LagrangeHost.Inventory.port_overlap/2` repeats the port arithmetic in Elixir over products, guests, the slot table and `lagrange_host_reserved_ports`. `LagrangeHost.Playbook.derive/7` generates one `site.yml` per product with the machine pre-tasks, the roles and the ledger post-task, and `mix host.converge` runs it under the product's pinned `ansible-core`. The drift role already runs a check-mode converge on a timer from the deploy-pushed tree at `/opt/<p>/build/ops/ansible/site.yml`.

Two live machines are constrained by this. `130.17.18.224` carries Axonn as owner at `4000`/`4370`, `4100`/`4470`, port mapper `4369`, subordinate ids from `200000`, and Reelsberry as guest at `4200`/`4570`, `4300`/`4670`, `4371`, `265536`. Any new allocation that moves one of those numbers restarts a slot or a cluster, which the migration forbids.

`harden-the-shared-host` is in flight on the same roles. Its requirements say owner and guest; after this change they mean the host's converge and a tenant's. The scenarios do not change meaning, only the actor's name.

## Goals / Non-Goals

**Goals:**

- One code path for three declaration shapes: a host repo, a tenant repo, and a product alone. No branch is keyed on which repository is running, only on what the inventory declares.
- Numbers come from one formula in one Elixir module, written once to a committed file, so Ansible, the drift timer and `port_overlap/2` all read the same table and none computes.
- Every file the migration touches is read back before and after, so "nothing restarts" is a scenario and not a promise.

**Non-Goals:** as listed in the proposal. The design-level one is that the host repo converges as the same operator user and the same root as a tenant. Sole writing is a discipline the role code holds and the snapshot proves, as it was for owner and guest.

## Decisions

### Where the host declaration lives: a host repo

A host repo is a Mix project like a product's `ops/` without the product. It depends on `lagrange` at a pin, holds `ops/host.exs` with `kind: :host`, an inventory with one machine per host under `platform`, `group_vars/all/tenants.yml` with `lagrange_tenants`, the generated `allocation.yml` and `site.yml`, `tools.pin` and an escrow directory. `mix host.converge`, `mix host.status`, `mix lagrange.upgrade`, `mix lagrange.host.playbook` and `mix host.escrow_*` work from it unchanged in form.

```elixir
# ops/host.exs in the host repo
%{kind: :host}
```

```yaml
# group_vars/all/tenants.yml
lagrange_host_name: axonn-prod
lagrange_tenants:
  - name: axonn
    index: 0
    domains: [axonn.example]
    extensions: [lagrange_hosting, lagrange_model_access]
    edge:
      lagrange_hosting: {base_domain: axonn.example}
  - name: reelsberry
    index: 1
    domains: [reelsberry.example, www.reelsberry.example]
```

Why a repo rather than a directory in the Lagrange repo: `openspec/config.yaml` forbids a package that names a product or a machine, and the host's inventory names both. Why not the owner product's repo: that is the problem the proposal names. Why one repo may hold several machines: `Inventory.resolve/3` already refuses several platform hosts without `--host`, so a second machine is a second inventory host and nothing else.

Against "products are the moving parts, Lagrange is frozen": the host repo moves on three events only, a tenant added or retired, a domain changed, and a Lagrange pin bump the operator chooses. Its pin is independent of every tenant's. A tenant's feature wait on the host's pin is now bounded by the host contract integer, which is what `harden-the-shared-host` already defines, and a tenant whose pin needs a newer contract refuses naming it, as a guest does today.

Rejected: a host declaration inside Lagrange's own repo with an operator overlay (a package naming a machine). A registry on the machine the tenants write to (a second writer of the edge and the firewall, and a daemon or a cron to reconcile it). A tenant that carries the host's declaration as a sub-inventory (the owner shape with a new name).

### Three shapes, one code path

`LagrangeHost.load/1` gains `kind`, `:product` by default and `:host` when set, and a host declaration has no `release`. `Playbook.derive` emits one `site.yml` with two plays. The host play runs when the inventory sets `lagrange_tenants`; the tenant play runs when it sets `lagrange_host` or when it sets neither. A product alone sets neither, so `lagrange_tenants` defaults to one row, `{name: lagrange_product, index: 0, domains: lagrange_phx_host_default}`, and both plays run from one repo. A host repo runs only the host play because it has no product. A tenant repo runs only the tenant play because it names a host.

| Inventory sets | `lagrange_tenants` resolves to | Plays |
|---|---|---|
| `lagrange_tenants` | the rows | host |
| `lagrange_host: NAME` | the ledger's rows | tenant |
| neither | one row at index 0 | host, then tenant |
| both | refused by name | none |

The gate variable is `lagrange_host_tenant`, true in the tenant play and false in the host play. Every `when: not lagrange_host_guest` becomes `when: not lagrange_host_tenant`, and a product alone sees the host play write machine files and the tenant play write its own, which is the order the owner saw. The rename is mechanical and one commit per role.

Rejected: a third gate value for "alone" (a product alone is the host and a tenant, and a third value is a third set of branches to keep right).

### Allocation from an explicit index

`LagrangeHost.Allocation.row/1` takes a tenant row and returns its numbers:

```elixir
%{
  slots: %{"a" => %{port_base: 4000 + 200 * i, dist_port: 4370 + 200 * i},
           "b" => %{port_base: 4100 + 200 * i, dist_port: 4470 + 200 * i}},
  epmd_port: 4369 + 2 * i,
  subid_start: 200_000 + 65_536 * i,
  subid_count: 65_536,
  db_connections: 22
}
```

Index 0 and 1 reproduce the live machine, which is why the constants are those and not rounder ones. Slot ranges are six wide and sit at the bottom of each hundred; a dist port sits 370 above its slot's base, at 70 of a hundred; the port mapper ports are odd numbers from `4369` up to `4399`, so none is a slot or a dist port. Sixteen indexes take `4000` to `7470`, below `9000` and clear of every reserved port, and the test proves it for every index rather than by inspection. Sixteen is a ceiling, not a target. A machine of 7 GB holds two.

Why an explicit `index` and not the list position: removing a tenant would shift every later one, which moves ports under serving slots. Why not a ledger-recorded index assigned on first converge: the host repo's controller then cannot compute the table without the machine, a review cannot read it in git, and two machines built from one declaration would allocate differently. An explicit index is a number a reviewer sees in the diff, and the retirement rule, that an index is never reused while a tenant retires, is a line in the declaration's comment and a check against the ledger's rows.

`mix lagrange.host.playbook` writes `group_vars/all/allocation.yml` beside the generated `site.yml`, holding `lagrange_host_allocation` as resolved rows, with the same header and the same staleness check `site.yml` has. `mix host.converge` refuses a stale file naming the command. Ansible reads the table and never computes it. `port_overlap/2` keeps its name and its property test, now over allocated rows and `lagrange_host_reserved_ports`, so a future reserved port inside an allocated range is caught by the same guard that catches a hand-edited row.

Rejected: computing in a Jinja filter as well (two formulas drift, which is what `host_ledger.py` and `inventory.ex` already show). Letting the operator override a number per row (the escape hatch that recreates hand-picked ports).

### The ledger in host form, and adoption

```json
{
  "host": "axonn-prod",
  "contract": 2,
  "tenants": {
    "axonn": {"index": 0, "slots": {...}, "epmd_port": 4369, "subid_start": 200000,
              "db_connections": 22, "domains": ["axonn.example"]},
    "reelsberry": {"index": 1, "slots": {...}, "epmd_port": 4371, "subid_start": 265536,
                   "db_connections": 22, "domains": ["reelsberry.example"]}
  }
}
```

`host_ledger.py` gains `lagrange_host_ledger_adopt`, which reads an owner-form ledger and returns the host form when every tenant's allocation equals the held `slots` and `epmd_port`, or the first difference as text. `lagrange_host_refusal` loses its owner and guest branches and keeps the tenant branch: no ledger, another host, no row, a removal named by a tenant. The contract integer moves to `2`, and a tenant at contract `1` code reading a host-form ledger finds no `owner` key and refuses, which is the right answer for a tenant that has not moved its pin yet.

### The edge site is rendered, not copied

`platform/templates/tenant-site.caddy.j2` renders from the tenant's row:

```
{{ domains | join(", ") }} {
  encode zstd gzip
  {% for part in handles %}{% include part.handle %}{% endfor %}
  handle {
    reverse_proxy 127.0.0.1:{{ a.port_base }} 127.0.0.1:{{ b.port_base }} {
      lb_policy first
      health_uri {{ serving_path }}
      health_interval 1s
    }
  }
}
```

`serving_path` defaults to `/_lagrange/serving` and a row may set `serving_path`. `handles` are the handle templates of the edge parts the row's `extensions` name, in the order the extensions are listed. The site holds no other route, so `/store/*` is in a site only when its row names `lagrange_storage`. The slot env template reads the row's slots from `lagrange_host_allocation` instead of `lagrange_slot_table`.

`caddy_sites.yml` is a `template` loop over `lagrange_host_allocation`. Each rendered file goes through `caddy validate` on its standard input before any file lands, in check mode too, and `caddy validate` runs on the assembled configuration before the reload handler.

### The edge is assembled from the extensions' edge parts

The machine's `Caddyfile` in the host repo holds global options and nothing else, through `lagrange_caddy_src` as today. The host's converge adapts it alone and refuses one that defines a site or a route, naming the file. It appends one `import` per rendered file, as `caddy_sites.yml` already does. A product never ships Caddy text. A gap in edge behaviour is a platform change to an extension's edge part, released with a Lagrange ref.

An extension declares its edge part in its `roles.exs`, beside its roles and vars. A package with no roles may hold a manifest with only an edge part, and the playbook then lists it in a row's `extensions` like any other.

```elixir
# packages/lagrange_hosting/priv/ansible/roles/roles.exs
edge: %{
  site: "edge/sandboxes.caddy.j2",
  env: "edge/sandboxes.env.j2",
  settings: %{
    "base_domain" => :host_name,
    "tls_issuer" => {:one_of, ~w(acme internal)},
    "tls_issuer_lifetime" => :duration
  },
  required: ["base_domain"],
  exclusive: true,
  catch_all: true,
  runtime_routes: %{server: "srv0"},
  globals: ~w(on_demand_tls.ask servers.ask metrics.per_host admin persist_config),
  contract: %{"ask_port" => 4009, "ask_path" => "/internal/tls/authorize",
              "slot_offsets" => %{"platform" => 0, "ask" => 1, "frame" => 2,
                                  "gallery" => 4, "admin" => 5}}
}

# packages/lagrange_storage/priv/ansible/roles/roles.exs
%{edge: %{handle: "edge/store.caddy.j2", contract: %{"objects_port" => 9000}}}
```

Each field has one job.

- `site` renders top-level site blocks to `/etc/caddy/sites/<tenant>-<extension>.caddy`. `handle` renders routes the row's own site includes.
- `env` renders lines into `/etc/caddy/caddy.env` for the global options that read the environment. The fragments themselves hold literal values.
- `settings` names each value the part reads from the row and its type. Machine values stay in the host row under `edge`, keyed by extension. `mix lagrange.host.playbook` checks them when it writes `allocation.yml`. It refuses an extension the row does not name, a setting the part does not declare, a value of the wrong type and a required setting left out, names the row and the setting, and writes nothing. A row key no requirement declares is refused the same way. No type takes Caddy text. `:host_name` is a DNS name, `:duration` is digits and one of `ms`, `s`, `m`, `h`, `d`, and `{:one_of, words}` is one of the words. `tls_issuer_lifetime` carries the issuer option Axonn's live Caddyfile passes in `$AXONN_TLS_ISSUER_OPTIONS` (`lifetime 7d` on dev, nothing in production).
- `exclusive` holds the part to one row per machine. A second row naming it is refused before anything is written, naming both rows and the extension. `mix host.converge` runs the same check, so a hand-edited `allocation.yml` meets it too.
- `catch_all` marks a site that serves every host name, and it requires `exclusive`. Its row renders no site of its own, because the catch-all serves the row's domains, and the row's handles go inside the catch-all instead. Its file is the last import, so every named site precedes it. Caddy sorts a site without a host after named ones as well, and step 0's `caddy adapt` shows the catch-all as the last route of its server.
- `runtime_routes` names the server the part's release writes at runtime through the admin socket. It requires `exclusive`, so a machine has one runtime writer at most. The next section holds its rules.
- `globals` lists the global options the part needs. The host's converge reads them from the adapted machine `Caddyfile` and refuses when one is missing, naming it.
- `contract` is what the fragment relies on from the tenant's release: the machine ports it listens on, the slot port offsets it routes to and the paths it asks. Contract ports join the claims `port_overlap/2` checks.

`lagrange_hosting`'s part is the sandbox edge, read from Axonn's live `ops/caddy/Caddyfile`. Its site file holds the ask site `http://127.0.0.1:4009` and the `https://` catch-all with on-demand TLS, the frame, gallery and admin handles, `/_<tenant>/assets/*` to the object store, and the platform handle last. Upstreams are the row's slots plus the contract's offsets, the base domain and issuer are the row's settings, and the health path is the row's `serving_path`. Its env is `LAGRANGE_ASK_ENDPOINT` for the global `on_demand_tls` block. These are the lines `caddy.env.j2` renders today from the row whose `extensions` names `lagrange_hosting`, moved into the part.

`lagrange_storage`'s part is one handle, the browser's direct upload as both live sites carry it. The URL was signed for the store's own address, so the Host goes up as the upstream's, and anything but a `PUT` answers 405.

```
handle_path /store/* {
  @not_put not method PUT
  respond @not_put 405
  reverse_proxy 127.0.0.1:9000 {
    header_up Host {upstream_hostport}
  }
}
```

Fragments render from the host's Lagrange pin, and the release behind them runs at the tenant's. The host's converge writes each part's `contract` into the ledger row of the tenant that holds it. A tenant's converge compares that with the `contract` its own pin's extension declares and refuses before any change when they differ, naming the extension and the first differing field. A contract changes only with the host contract integer, so a host and a tenant that agree on the integer agree on every contract.

Axonn's live Caddyfile has no named site. Every host name it serves goes through the catch-all, its own domains included, which is why its row renders the `lagrange_hosting` part and no site of its own. Reelsberry's live site is the tenant template plus the `lagrange_storage` handle. The migration diffs `caddy adapt` before and after rather than trusting either render, and a difference stops the migration until the part covers it.

Rejected: a tenant registers its site through a helper the host installs (a second writer of `/etc/caddy`, and a tenant that can take the edge down). A product snippet, a row or inventory key holding Caddy text rendered into the tenant's site (a hand-written file by another name, and one bad snippet fails `caddy validate` for every tenant). A product-owned Caddyfile (the owner form again, with the machine's edge waiting on one product's pin). Settings as free strings or maps (Caddy text comes back in through a value). A `capabilities` row key in place of `extensions` (the playbook already derives `extensions` from the product's Lagrange extensions, and two lists of one fact drift apart).

### Runtime routes have a namespace

`Lagrange.Hosting.Routing.CaddyClient` writes sandbox routes to `srv0` over `/run/caddy-admin/admin.sock` while the release runs. The host neither renders nor owns them. The namespace of a tenant whose part declares `runtime_routes` is every route and error route on that server whose `@id` starts with the tenant's name and `-`. A tenant name holds no `-`, which `Allocation.rows/1` checks, so one tenant's prefix never starts another's.

The writer's prefix is the product's name instead of the literal `axonn-`, which is the same string for Axonn, so nothing moves on the live machine. `place/3` already puts the new set at the front and keeps every other route and error route in content and order. A property test holds that, so a write changes nothing outside the namespace. The release account of the tenant holding the part is the one tenant account in the `caddy` group, as Axonn's is today.

The host's drift cannot see this through Ansible check mode, which compares files. `lagrange-drift` gains an edge read-back. It reads the live configuration from the admin socket, drops the routes and error routes in each declared namespace, and compares the rest with `caddy adapt` of `/etc/caddy`. Any other difference is drift and names its first JSON path. A runtime write outside the namespace therefore shows up within one drift interval.

### Machine secrets belong to the host

`GARAGE_RPC_SECRET`, `PGBACKREST_CIPHER_PASS`, the pgBackRest repository keys and the pooler credentials move from the owner's `lagrange_generated_secrets` to the host play, stored under `/etc/lagrange/secrets` and escrowed from the host repo. The host play's secrets task reads each name from `/etc/<former owner>/secrets` when `/etc/lagrange/secrets` lacks it and the inventory sets `lagrange_host_adopts_from: <product>`, copies it, and only generates when neither holds it. The variable is a migration aid the operator removes after the first converge, and the task is idempotent either way. A product's generator list loses those names in the upgrader.

### Who writes what

The table from `host-two-products-on-one-machine`'s design stands with the words changed: every "owner" row is the host's play, every "guest" row is a tenant's. Three rows change meaning. `lagrange-as`, `lagrange-status` and `lagrange-drift` are the host's and run the host tree; a tenant has `<p>-as`, `<p>-status`, `<p>-drift` always, which is the guest's case made uniform. `/etc/lagrange/production-host` is the host's marker and `/etc/<p>/production-host` the tenant's. The tenant's accounts, subordinate id lines, slices and firewall rows are the host's from the allocation, as the guest's were from the owner's rows.

### Drift without a daemon

The host has no deploy, so no tree reaches the machine by `mix host.deploy`. The host play's last role synchronizes its own `ops/` tree to `/opt/lagrange/build/ops` with the package's roles beside it, and `lagrange-drift.service` runs `ansible-playbook --check` there as today's drift role does from `/opt/<p>/build`. A tenant's `<p>-drift` keeps checking its own tree. Two timers, two check-mode runs, no process between them.

### Vocabulary: tenant

The previous change rejected "tenant" because the word already names the tenants cluster and tenant isolation. This change takes it anyway, because the two meanings sit at different levels and never meet in one file: the Ash tenant is a row's scope inside a product, and a host tenant is a product on a machine. "Guest" implied a host that is also a product, which is the asymmetry this change removes.

### Reuse record

- `LagrangeHost.Inventory.port_overlap/2` and its `stream_data` property: kept as the guard over the allocation; the claim arithmetic moves to `Allocation` and the function reads rows instead of inventory shapes.
- `host_ledger.py`: kept; the owner branches go and an adoption filter joins.
- `Playbook.derive/7` and `mix lagrange.host.playbook`'s staleness check: reused for `allocation.yml`, same header and same refusal.
- `mix lagrange.upgrade` and the upgrader convention keyed by ref (`lagrange_billing.upgrade`, `lagrange_storage.upgrade`): the new `lagrange_host.upgrade` follows it, so a product's pin bump runs it without a new entry point.
- `accounts/tasks/account.yml`, `confinement/tasks/guests.yml`, `accounts/tasks/guest_accounts.yml`: the loops stay and read allocated rows; the files are renamed to `tenants.yml` and `tenant_accounts.yml`.
- The `drift` role: already a check-mode converge on a timer; the host's instance points at the host tree.
- `caddy_sites.yml` and `caddy.env.j2`: kept; copy becomes template, and the hosting lines of `caddy.env.j2` move into `lagrange_hosting`'s edge part.
- `roles.exs` and the playbook's literal reader: kept; an `edge` key joins `roles`, `parts` and `vars`.
- `CaddyClient.place/3`: kept; it already keeps every route it did not install, and only its prefix changes.
- `molecule/cohost` and its owner probe, snapshot and process id oracles: reused for host and tenants and for the migration scenarios.
- Considered and not adopted: Ansible's `community.general.random_string` and `lookup('password')` for allocation (they are not a function of the index); an Ansible `vars_plugin` to compute the table on the controller (a second place for the formula, in Python); Caddy's JSON API for per-tenant routes (a daemon or a persistent config store the host would then own).

### Enforcement

`mix lagrange.host.playbook` writes `allocation.yml` and `mix host.converge` refuses a stale one, so no converge runs on numbers the formula did not produce. `port_overlap/2` runs before every converge. The edge checks run in the same place: settings against each part's declared types, one row per exclusive part, no undeclared row key, and a machine `Caddyfile` with no site. `base/tasks/old_names.yml` gains the deleted variables and keys, so an inventory that sets one stops before any change and names the line. `role_scope_test.exs` asserts the manifest's scope holds `lagrange_host_tenant` and none of the deleted names. A `git grep` for each deleted name over `packages/` and `openspec/specs/` is the deletion sweep's oracle and runs in `mix precommit` through the existing dead-names check.

## Risks / Trade-offs

- [The parts do not cover Axonn's live site] → the migration runs `caddy adapt` on the old and the new configuration and diffs the JSON before the first host converge. A difference is a change to an edge part in this change, or a `serving_path` on the row, before the host converges. Nothing reloads until the diff is empty up to the health path.
- [A reload drops the runtime routes] → with `persist_config off`, any reload replaces the whole configuration, and sandbox routes are gone until `CaddyReconciler`'s next pass. The owner's converge has the same gap today, so this change does not widen it. A reload that carries the namespace across is a follow-up change.
- [`lagrange_storage` is not in a row's `extensions`] → the playbook lists packages with a role manifest, and 4.6 gives `lagrange_storage` one holding only its edge part. Reelsberry's render in step 0 shows whether its row names it.
- [Adoption passes but a number was never in the ledger, such as the owner's own `subid_start`] → the adoption filter compares what the owner form holds and reads `/etc/subuid` for the rest, and refuses when the machine's line differs from the allocation.
- [A tenant's converge at the old pin runs after the host has rewritten the ledger] → it finds no `owner` key and refuses before any change, which is the guest's existing behaviour for a ledger it cannot read. The operator moves the pin.
- [Two repos per machine for a single-product operator] → a product alone sets neither variable and keeps one repo; the second repo appears only with the second product.
- [The `tenant` word collides in reading] → it never appears in Ash or product code; it is a host-role and ledger term only.
- [Sixteen indexes] → a machine that needs more is a machine that needs a different port plan, and the refusal says so.

## Migration Plan

Steps on `130.17.18.224`, each with its check and its way back.

0. Build the host repo from Axonn's inventory: `axonn` index 0 with Axonn's domains, `extensions: [lagrange_hosting, lagrange_model_access]` and `edge: {lagrange_hosting: {base_domain: <Axonn's base domain>}}`, `reelsberry` index 1 with its domains, `lagrange_host_adopts_from: axonn`. The host repo's `Caddyfile` is the global options block of Axonn's `ops/caddy/Caddyfile` and nothing else. `mix lagrange.host.playbook` writes `allocation.yml`; its rows must equal the ledger on the machine byte for byte, read with `mix host.status`. `mix host.escrow_init`. `caddy adapt` the rendered `/etc/caddy` against the live one and stop on a difference. The diff is the acceptance check for both edge parts and Reelsberry's site. `mix host.converge --check` must show the ledger rewrite, the secrets copy, the site renders and nothing in any unit. Nothing has changed on the machine.
1. `mix host.converge` from the host repo. Checks: the ledger is host form with the same numbers; `/etc/lagrange/secrets` equals the owner's for the moved names; `nft list ruleset` differs only in comments; every slot, Postgres, Caddy and Garage `MainPID` is unchanged; the owner probe recorded 2xx throughout. Back: `mix host.converge` from Axonn at its old pin rewrites the owner-form ledger and copies the sites back; nothing else moved.
2. Axonn: `mix lagrange.upgrade <ref>`. The upgrader strips the guest row, `ops/caddy/sites/reelsberry.caddy`, `lagrange_default_slot_table` and the moved secret names, and fails naming `lagrange_host: axonn-prod` as the line to add to `group_vars/all/product.yml`. Add it, `mix host.converge --check` must show only `axonn-as`, `axonn-status`, `axonn-drift` and nothing in the slot env; then `mix host.converge`. Checks: slot env files byte for byte as before, process ids as before. Back: revert the pin commit, `mix host.converge`; the host-form ledger stays, so this back path requires the host repo's converge to have run, which step 1 did.
3. Reelsberry: the same, with `lagrange_host_owner: axonn` becoming `lagrange_host: axonn-prod` and `slots.yml` removed.
4. Escrow tags in each repo, commits, and a second converge of all three reporting no change.

Rollback before step 1 is nothing. After step 1 and before step 2, Axonn's old-pin converge restores the owner form. After step 2 or 3, each product rolls back by reverting its pin commit and converging, against the host-form ledger, which its old pin cannot read, so the rollback of a product is to the step 1 state, not to the owner form. No step moves a port, so no rollback restarts a slot.

## Open Questions

- Axonn's live Caddyfile was read for `lagrange_hosting`'s part. Step 0's `caddy adapt` diff answers whether the part needs more than `serving_path`. It changes a fragment line, not a spec or a task.
- Whether `harden-the-shared-host` is archived before this change lands. If after, its delta's `owner` and `guest` wording is corrected in `openspec-update-change` when it archives; if before, this change's deletion sweep covers the main specs. Either order works; the sweep's grep is the oracle.
