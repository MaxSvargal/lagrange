## Context

The pins and sources read for this change:

- Lagrange main `8170318af`;
- Axonn main `9db29dbe7`, whose inventory declares the tenant rows. Its earlier pin `3c750c545` still lists Reelsberry as a guest with a copied Caddy site;
- Reelsberry `9cc7d9279`.

`host-owns-the-machine` (in progress) made each product a tenant row with `domains`. It renders the row's site from `tenant-site.caddy.j2`, and `host_ledger.yml` derives `lagrange_phx_host_default` from the first domain. The release learns that first domain only through a product's own env template. LiveView's socket calls `Phoenix.Socket.Transport.check_origin/5`, which with the default `true` accepts only the endpoint's `url` host.

## Goals / Non-Goals

**Goals:**

- A live page works on every domain its tenant row lists, with no product restating the list.
- Every origin outside the list is refused, as it is today.

**Non-Goals:** see proposal.

## Decisions

### D1. One variable, in the platform's slot file

`slot.env.j2` gains `LAGRANGE_DOMAINS={{ lagrange_slot_domains | join(",") }}` when the list is non-empty. `host_ledger.yml` sets `lagrange_slot_domains` from `lagrange_ledger_row.domains` in the task that sets `lagrange_phx_host_default`.

- **Rejected: the release env template.** That template belongs to the product (`lagrange_release_env_template`), so every product would have to add the line. That is the duplication this change removes.
- **Rejected: one variable per domain, or JSON.** The values are host names, which cannot hold a comma, and the kernel's other list rows (`LAGRANGE_PLATFORM_ORIGINS`) are comma-joined.

### D2. The kernel row and the host fallback

`Lagrange.Platform.Kernel.endpoint_rows/0` gains three rows on `LAGRANGE_DOMAINS`, all placed before the `PHX_HOST` row:

- one writes `:lagrange_web_kit, :domains`: trimmed, lower-cased, de-duplicated hosts in the given order;
- one writes the endpoint's `url` from the first domain. The `PHX_HOST` row is applied after it, so a set `PHX_HOST` wins;
- one writes the endpoint's `check_origin` (D3).

`Product.Runtime` writes a row only when its variable is set, so with neither variable set nothing changes. Several rows on one variable is the pattern `Lagrange.Hosting.SandboxSettings` already uses.

- **Rejected: deriving `PHX_HOST` in Ansible only.** `lagrange_phx_host_default` already does that, and it only reaches a product whose template copies it.

### D3. `listed?/2` and when the row writes it

`LagrangeWebKit.Origin.listed?(origin, endpoint)` is true when:

- `same_origin?(origin, endpoint)` holds; or
- `origin` is `https` on port 443, and its lower-cased host is in `Lagrange.Config.get_env(:lagrange_web_kit, :domains, [])`.

A URI without a scheme or host is false, as in hosting's check.

The endpoint rows write `check_origin: {LagrangeWebKit.Origin, :listed?, [endpoint]}` when `LAGRANGE_DOMAINS` is set and the endpoint's loaded configuration has no `check_origin` key. A product that set its own check keeps it. A hosting product's check (`Lagrange.Hosting.Routing.Origin.valid?/1`) adds the listed domains to its configured hosts.

- **Rejected: always writing `check_origin`.** It would override Axonn's hosting check, which also accepts custom domains.
- **Rejected: a static `check_origin` list of `//host` strings.** Phoenix reads a static list when the socket starts. The MFA reads the configuration at connect time, as hosting's check does, so a test's `with_config/2` reaches it.
- **Rejected: `check_origin: :conn`.** It accepts whatever host the request named, and that defends nothing on a host that serves more than one tenant.

### D4. Enforcement

- Each scenario is in `proposed/contract.yaml`.
- `platform/FR-334/S2` refuses an unlisted host, an `http` origin on a listed host, and a listed host's unlisted subdomain. A check that accepted everything would pass S1 and fail S2.
- The playbook agreement test (`deployment/FR-122/S1`) picks up the new row.

### D5. URLs keep the first domain (decided 2026-11-21)

Decided 2026-11-21 by the orchestrator under the operator's standing best-practice instruction: option (a). The list widens only the socket's origin check. The endpoint's `url` host stays the row's first domain, so `url/1` helpers, mail links, cookies and redirects render one canonical host whichever alias served the page. The socket is what fails today, and a per-request host would make every rendered link depend on the alias a visitor typed. Rejected: (b) render `url/1` per request through `Plug.Conn.host`.

### Reuse record

| Candidate | Verdict |
|---|---|
| `lagrange_ledger_row.domains` and `host_ledger.yml`'s first-domain fact | Reused; the list sits beside it |
| `slot.env.j2` and its `EnvironmentFile` | Reused; one line |
| `Lagrange.Platform.Kernel.endpoint_rows/0` | Extended by one row and one fallback |
| `LagrangeWebKit.Origin.same_origin?/2` and `normalize/1` | Reused inside `listed?/2` |
| `Lagrange.Hosting.Routing.Origin.valid?/1` `configured?` | Extended to read the list |
| `check_origin: :conn` and static lists | Rejected (D3) |

## Risks / Trade-offs

- [An origin check widened by mistake opens sockets to cross-site use] → `listed?/2` accepts only exact hosts over `https:443`. S2 proves the refusals, and the list comes only from the host's own row.
- [A product's compile-time config sets `check_origin` in a file the row cannot see] → The row reads the endpoint's loaded application env, which includes every `config/*.exs` file `runtime.exs` runs after.
- [`PHX_HOST` and the first domain disagree] → A set `PHX_HOST` wins, and both stay accepted, because the list holds every domain.

## Migration Plan

1. Land the slot line, the row and fallback, `listed?/2` and the hosting clause.
2. Converge the host. Each slot's file gains `LAGRANGE_DOMAINS`, and a restart picks it up.
3. Products drop `PHX_HOST` from their env templates when they choose. Nothing breaks while they keep it.
4. Rollback: removing the slot line leaves the endpoint's own origin accepted, which is today's behaviour.

## Open Questions

None.
