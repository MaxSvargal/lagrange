## Why

A product served on several domains loses its live pages on every domain but one. The host's tenant row lists the domains: Axonn's inventory gives Reelsberry three (`axonn@9db29dbe7:ops/ansible/inventory/group_vars/all/products.yml:8-11`). The platform role renders all of them into the tenant's Caddy site (`packages/lagrange_host/priv/ansible/roles/platform/templates/tenant-site.caddy.j2:2`), so each one serves pages. The release, though, never learns the list:

- The endpoint's `url.host` comes from `PHX_HOST` alone (`packages/lagrange_kernel/lib/lagrange/platform_kernel.ex:282`).
- LiveView's default `check_origin` accepts only that host. A page served at `www.reelsberry.com` or `reelsberry.axonn.io` renders, then its socket is refused, and the page never comes alive.

Today the only fix is for each product to restate its domains in `check_origin` or in `LAGRANGE_PLATFORM_ORIGINS`. That duplicates the inventory, and the two drift as soon as a domain is added to the row. The shortcut some products reach for, `check_origin: false`, opens every tenant's socket to cross-site use.

## What Changes

- **The host gives each slot its row's domains** (`deployment/FR-521`). The platform role writes `LAGRANGE_DOMAINS=<domains, comma-joined, in row order>` into each slot's environment file when the tenant's ledger row lists domains. This file is the one `product@.service.j2` already loads. A row without domains writes no line.
- **The kernel reads the list** (`platform/FR-333`). A `config_keys` row for `LAGRANGE_DOMAINS` writes `:lagrange_web_kit, :domains` as lower-cased hosts. When `PHX_HOST` is unset, the endpoint's `url` host is the list's first domain, so a product template can stop setting `PHX_HOST` from `lagrange_phx_host_default`. A set `PHX_HOST` still wins.
- **The live socket accepts the listed domains and nothing else** (`platform/FR-334`).
  - `LagrangeWebKit.Origin.listed?/2` (`{LagrangeWebKit.Origin, :listed?, [endpoint]}`) is true for the endpoint's own origin, or for an `https` origin on the default port whose host is in the list.
  - The kernel's endpoint rows write that MFA as `check_origin` when `LAGRANGE_DOMAINS` is set and the product's endpoint configuration sets no `check_origin` of its own.
  - `Lagrange.Hosting.Routing.Origin.valid?/1` treats a listed domain as configured, so a hosting product's platform socket takes the same list.
  - Nothing writes `check_origin: false`.
- **Adoption.**
  - Axonn's row lists only `axonn.io` today. It drops the `PHX_HOST` line of its env template, and its platform-origins block takes the list.
  - Reelsberry gets live pages on `www.reelsberry.com` and `reelsberry.axonn.io` from the pin alone, and drops its `PHX_HOST` line.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: each slot's environment carries its tenant row's domains.
- `platform`:
  - the kernel reads the domains and defaults the endpoint host to the first one;
  - the live socket accepts the listed domains and refuses every other origin.

## Impact

- **Order:** `host-owns-the-machine` (in progress, `deployment/FR-229`) renders the tenant site and the ledger row this change reads, so it lands first.
- `lagrange_host`:
  - `roles/platform/templates/slot.env.j2` writes `LAGRANGE_DOMAINS` from the ledger row;
  - `roles/platform/tasks/host_ledger.yml` sets the list beside `lagrange_phx_host_default`.
- `lagrange_kernel`: `Lagrange.Platform.Kernel`'s endpoint rows gain the `LAGRANGE_DOMAINS` row, the `url` host fallback and the `check_origin` default.
- `lagrange_web_kit`: `LagrangeWebKit.Origin.listed?/2`.
- `lagrange_hosting`: `Lagrange.Hosting.Routing.Origin.valid?/1` reads the list beside its configured origins.
- Axonn, once it takes the pin:
  - `ops/ansible/templates/axonn.env.j2` drops `PHX_HOST`;
  - `config/runtime.exs` stops joining hosts by hand for the platform origins.
- Reelsberry, once it takes the pin: `ops/ansible/templates/reelsberry.env.j2` drops `PHX_HOST`. No code changes.

## Non-Goals

- **Custom domains a hosted app's owner attaches.** `Lagrange.Hosting.Routing.Origin` already reads `DomainRegistration` at connect time. This change is about the tenant row's own domains.
- **Redirecting aliases to the apex.** Whether `www` or the alias redirects is the edge's choice. This change only makes the socket work wherever a page is served.
- **Per-request URL hosts.** `url/1` helpers keep the row's first domain; the list widens only the socket's origin check (design D5).
- **`check_origin: false` in `:dev`.** The generated `config/dev.exs` keeps it for `localhost` work. A production guard against it is a separate finding.
- **A host with no tenant row.** A single-product host without a host declaration writes no `LAGRANGE_DOMAINS`, and its socket accepts the endpoint's own origin as it does today.

## Evidence

- **Lagrange**
  - `packages/lagrange_host/priv/ansible/roles/platform/templates/tenant-site.caddy.j2:2` serves every domain in the row.
  - `packages/lagrange_host/priv/ansible/roles/platform/tasks/host_ledger.yml:50-53` sets `lagrange_phx_host_default` from the row's first domain and nothing else.
  - `packages/lagrange_host/priv/ansible/roles/platform/templates/slot.env.j2:1-15` is the platform's per-slot environment, and `packages/lagrange_host/priv/ansible/roles/platform/templates/product@.service.j2:12` loads it.
  - `packages/lagrange_kernel/lib/lagrange/platform_kernel.ex:282` and `:264` write `url: [host: PHX_HOST, port: 443, scheme: "https"]` and nothing about origins.
  - `packages/lagrange_web_kit/lib/lagrange_web_kit/origin.ex:64-67`: `same_origin?/2` compares against the endpoint's one URL.
  - `packages/lagrange_hosting/lib/lagrange/hosting/routing/origin.ex:31-34` checks the configured platform origins, then `DomainRegistration`.
- **Axonn**
  - `axonn@9db29dbe7:ops/ansible/inventory/group_vars/all/products.yml:1-11` declares the two rows.
  - `axonn@9db29dbe7:config/config.exs:409` uses hosting's MFA.
  - `axonn@9db29dbe7:config/runtime.exs:158-178` joins `PHX_HOST` and `LAGRANGE_PLATFORM_ORIGINS` by hand and raises on an empty set.
  - `axonn@9db29dbe7:ops/ansible/templates/axonn.env.j2:14-17` sets `PHX_HOST` from `lagrange_phx_host_default`.
- **Reelsberry**
  - `reelsberry@9cc7d9279:config/dev.exs:15` is its only `check_origin`, so production takes LiveView's default: the `PHX_HOST` host alone.
  - `reelsberry@9cc7d9279:ops/ansible/templates/reelsberry.env.j2:14-16` sets `PHX_HOST` to the first domain.

## Consumers

- `config/runtime.exs` in Axonn restates its origins by hand, and `ops/ansible/templates/axonn.env.j2` sets `PHX_HOST` from the row.
  Cost: one template line, one kernel row with a fallback, one web kit function and one clause in hosting's check.
  Escape hatch: a product endpoint that sets its own `check_origin` keeps it, and a set `PHX_HOST` still names the endpoint host.
- `ops/ansible/templates/reelsberry.env.j2` in Reelsberry. Its live pages work on every domain in its row once it takes the pin.
