## Context

`port-the-products-to-the-standard-connection` defines one product shape
and moves health, export and telemetry into the platform. This change
generates that shape and removes the rest of what a product restates.
The extension mechanism already lets a package contribute children
(`Lagrange.Platform.tree/3`, `Boot.gathered(:children, oban)`).

## Decisions

### D1. The generator is an Igniter task over the standard shape

`mix lagrange.new` composes Phoenix's `phx.new`-free skeleton with
Igniter: it writes the files `Lagrange.Product.Wiring` checks, then runs
`lagrange_gen.install` for the gates. Its output is checked by the
Wiring findings, so the generator and the shape cannot drift.
Alternative: a template directory copied with EEx (rejected: Igniter is
already the codemod engine, and the same steps then serve the
upgrader). `lagrange_gen.new` stays for tenant applications.

### D2. `Lagrange.Resource.Tenant` is a `use` macro over Ash's options

It expands to `use Ash.Resource` with the data layer, authorizer,
extensions and fragments, and merges caller options. Mechanism options
(`history:`, `archival:`) map to extensions when the package that holds
them is loaded and fail compilation otherwise. RESHER's
`Resher.Resource` is the model.

### D3. Children come from extensions

`LagrangeWeb.Extension`, `LagrangeAdminWeb.Extension` and
`Lagrange.ModelAccess.Extension` return their children through the
existing `children` callback. The admin endpoint's child is returned
only when its host key is set.

### D4. One source per wiring fact

`Lagrange.Platform.init/1` reads `:product` with `Keyword.get/2` and falls
back to config; `same_product!/1` goes. Domains default to the OTP app's
`ash_domains` (Ash's own convention). Queues become a `queues` section
of the product DSL, read by `oban/2`.

### D5. A framework migration path

`Lagrange.Platform.Repo` adds the framework's `priv/repo/migrations`
directories to the repo's migration paths, ordered before the product's.
Ecto supports several migration paths per repo; AshPostgres generates
into the product path only, so the framework's own generated migrations
live in the kernel.

## Reuse record

- Igniter 0.8.5 (locked) for the generator, as the upgrader uses it.
- `Lagrange.Product.Wiring` findings as the generator's oracle.
- The extension `children` callback and `Boot.gathered/2`.
- Ecto multiple migration paths (`Ecto.Migrator.run/4` with a path
  list) for D5.
- `AshOban.config/2` for queues, already called in `tree/3`.
- Rejected: `mix phx.new` plus a patch script (writes the 505-line
  components this change removes); a framework-only repo for migrations
  (a second database connection per product).

## Enforcement

- `platform/FR-147/S1` is a slow tagged test that runs the generator and
  `mix prepush` in a tmp dir; it runs in the prepush heavy lane.
- `platform/FR-148` and `FR-149` are fixture product boot tests.
- `platform/FR-150` is an upgrade test over a fixture product's git tree.
- `tenancy/FR-034` reuses `Lagrange.TestKit` tenant isolation cases.

## Risks / Trade-offs

- [Migration order] a product migration that assumes a framework table
  shape could run before the framework's change on an old database; the
  framework path always runs first, and its migrations only add.
- [Five children move] Axonn's admin start condition becomes config;
  the upgrade notice names the key.

## Migration Plan

Land the `use` and the extension children first (no product change
needed), then the wiring defaults with an upgrade step, then the
migration path, then the generator, whose test needs all of them.

## Open Questions

None.
