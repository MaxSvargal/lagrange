## Context

The pins and sources read for this change:

- Lagrange main `8170318af`;
- Axonn `3c750c545`;
- Reelsberry `9cc7d9279`, pinned to an older Lagrange that still names the hooks `LagrangeWeb.Shell.Hooks`.

`LagrangeWeb.Hooks` (`platform/FR-062`) already groups the shell's hooks into stages. `LagrangeWebKit.Origin` reads and compares origins. `generate-a-product-that-boots-from-its-declaration` (approved) returns kit children from extensions, and starts the admin kit's endpoint only when its host key is set. `finish-the-extension-surface-for-products` lets both products list the web kit's extension, which this change's endpoint children need.

## Goals / Non-Goals

**Goals:**

- A product's live session names its scope, and the shell supplies the chain.
- A product's extra endpoint is one declaration line, not four wiring sites.

**Non-Goals:** see proposal.

## Decisions

### D1. `lagrange_live_session/3` with three scopes

`lagrange_live_session name, scope: scope, on_mount: product_hooks, ...rest` expands to `Phoenix.LiveView.Router.live_session/3`:

| Scope | `session:` | `on_mount:` before the product's hooks |
|---|---|---|
| `:public` | none | `{LagrangeWeb.Hooks, :sandbox}`, `{LagrangeWeb.Hooks, :locale}` |
| `:account` | `{AshAuthentication.Phoenix.LiveSession, :generate_session, [otp_app, []]}` | `:sandbox`, `{AshAuthentication.Phoenix.LiveSession, {:set_otp_app, otp_app}}`, `:member`, `:locale` |
| `:tenant` | the same, with `[{LagrangeWeb.Hooks, :session, []}]` | `:sandbox`, `set_otp_app`, `:member`, `:tenant`, `:locale` |

- `otp_app` defaults to `:lagrange_kernel`, the app whose domains hold the accounts, and the macro accepts `otp_app:`.
- `rest` (`layout:`, `root_layout:`) passes through unchanged.
- An unknown scope fails compilation with the three names.
- **Rejected: `LagrangeWeb.live_view/0` adding the hooks.** A `live_session`'s hooks run before a module's own `on_mount`, which is why `lagrange_web.ex:64-67` tells products to prepend the sandbox hook.
- **Rejected: a hook per scope (`{LagrangeWeb.Hooks, :tenant_scope}`).** The session generator is a separate `live_session` option, so a hook alone cannot carry it.

### D2. An `endpoints` section in the product declaration

```elixir
endpoints do
  endpoint AxonnWeb.FrameEndpoint, otp_app: :axonn_web, port: {"FRAME_PORT", 4002}, host: {:base_domain, "frames-" <> String.duplicate("0", 32)}, isolated: true
  endpoint AxonnWeb.GalleryEndpoint, otp_app: :axonn_web, port: {"GALLERY_PORT", 4004}, host: {:base_domain, "gallery"}, isolated: true
  endpoint AxonnAdminWeb.Endpoint, otp_app: :axonn_admin, port: {"ADMIN_PORT", 4005}, host: {:variable, "LAGRANGE_ADMIN_HOST"}
end
```

- `Lagrange.Product.Runtime.config/2` derives rows for each endpoint:
  - `url: [host:, port: 443, scheme: "https"]`, `http: [ip: {127, 0, 0, 1}, port:]` and `server: true`;
  - the base domain is `LAGRANGE_BASE_DOMAIN`, falling back to `PHX_HOST`, as `axonn@3c750c545:config/runtime.exs:133-134` does;
  - nothing is written while the host is unresolved, so `config/dev.exs` keeps its local values.
- The derived variables go into the name table, so the playbook writes them (`deployment/FR-122`).
- **Rejected: an `Endpoint` extension per product.** It would be a module with one callback per endpoint, which the declaration says in a line.
- **Rejected: the product's application starting the endpoint with a departure.** That is today's four-site wiring.

### D3. The web kit starts the declared endpoints

`LagrangeWeb.Extension.children/1` returns each declared endpoint after the product's main endpoint, whose `url` host is set in its app's env. For an endpoint without a host it returns nothing and logs one warning naming the variable, as `AxonnAdmin.Application` does today. `Lagrange.Product.Shape.children/1` treats a declared endpoint as wired, so no departure is needed.

### D4. The isolated-origin refusal

For an `isolated: true` endpoint, the web kit computes `LagrangeWebKit.Origin.of_config/1` of its config and of the main endpoint's. It raises before the listener opens when the first is `nil` or the two are equal. The message names both endpoints and the origin, as `AxonnWeb.FrameEndpoint.Guard` does. Refusing here follows the product rule, because serving would be a security hole: the frame carries `allow-same-origin`, and on the product's origin an agent's script reads the session.

- **Rejected: a warning.** The failure is silent in use, and the harm is a session read across origins.

### D5. Enforcement

- Each scenario is in `proposed/contract.yaml`.
- The macro's expansion is tested against the hook order that `LagrangeWeb.Hooks.hooks/1` returns, so a new stage changes one place.

### D6. Axonn spells out the frame host's tenant label (decided 2026-11-21)

Decided 2026-11-21 by the orchestrator under the operator's standing best-practice instruction: option (a). The `host:` forms stay `{:base_domain, label}` and `{:variable, name}`, and Axonn's declaration writes the frame label `"frames-" <> String.duplicate("0", 32)` itself, as D2 shows. Only Axonn serves per-tenant frames today, so a `{:tenant_subdomain, "frames"}` form would be a platform shape with one consumer. Rejected: (b) the platform adds that form now. A second product that serves tenant subdomains reopens this as its own change.

### Reuse record

| Candidate | Verdict |
|---|---|
| `LagrangeWeb.Hooks` stages and `session/1` | Reused as the chain the macro emits |
| `LagrangeWebKit.Origin.of_config/1` | Reused by the isolated-origin refusal |
| `Lagrange.Product.Runtime.config/2` | Extended with the endpoint rows |
| `Lagrange.Product.Shape.children/1` | Extended to count a declared endpoint |
| `LagrangeWeb.InternalEndpoint.Guard` | Kept: it checks loopback binding, a different invariant |
| Axonn's two guards | Replaced by D4; their message text moves |

## Risks / Trade-offs

- [The macro's order differs from a product's hand order, such as a product hook placed before `:locale`] → The product's hooks always follow the shell's. Task 4.1 records any Axonn hook that read the locale before it was set.
- [A derived row overwrites a product's custom endpoint config] → The product's `config/runtime.exs` still runs after the `Product.Runtime` line, and its `config` wins.
- [An endpoint logged as off in production goes unnoticed] → `mix lagrange.doctor` lists a declared endpoint without a host as a warning, through the same boot check.

## Migration Plan

1. Land the macro, the section, the rows and the start.
2. Each product swaps its live sessions one at a time; the old form keeps working.
3. Axonn declares the endpoints, then deletes the runtime blocks, the guards, `guarded/2` and the departures in one commit.
4. Rollback: remove the `endpoints` section and restore the deleted blocks from git.

## Open Questions

None.
