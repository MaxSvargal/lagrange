## Why

Lagrange now runs two products and still introduces itself as the first one.
On a Reelsberry deployment a model is told its reader "reads Axonn", the tool
it calls is `mcp__axonn__say`, a person's browser holds `_axonn_passkey`, a
domain owner is told to publish `_axonn-join`, a host probes `/_axonn/serving`,
a workspace holds `.axonn-db.env` and `refs/axonn/generated`, and
`Lagrange.Billing.seed_plans/0` writes Axonn's price list.

`retire-the-axonn-names` moved the framework-owned names and froze the rest as
contracts. It classified by who could break, so its allowlist calls 75 rows
"product-facing" whether a person reads the name or only a module attribute
does. This change takes the second cut: by who sees the name.

Depends on: `retire-the-axonn-names` (archived).

## What Changes

- **A name a person or model reads takes the product's declaration.**
  `Lagrange.Config.product_slug/0` derives from `identity.name`, so Axonn's deployed
  values stay byte-identical and Reelsberry gets its own: DNS labels, cookies,
  the MCP server name, the cgroup, slice and drift defaults, and the language
  fragment.
- **A name an operator or workspace reads takes a neutral platform name**
  with an accepted-old-value window: the serving path, `LAGRANGE_DB_*`,
  `LAGRANGE_AI_*`, the generated-app env files, git refs, `.lagrange/`,
  `lagrange.yaml`, test containers, the OpenSpec schemas.
- **BREAKING for a product:** `seed_plans/0` no longer has a default file. The
  product declares `config :lagrange_billing, :plans_path`. Upgrade notes in
  `packages/lagrange_kernel/UPGRADING.md` say what a product does for each
  renamed value. Most need nothing, and none needs a code step.
- **The gate holds the definition of done.** `OldNames` also reads `docs/`,
  `openspec/specs/`, `openspec/adr/` and the root configuration, fails on a
  row that covers nothing, and every remainder carries a reason.
- **Citations to specs that stayed with Axonn are settled:** the
  `axonn-*` ones fall now, the `design/` and `studio/` ones per
  `dangling-citations.tsv`.

Out of scope: the `axonn:*` browser events, `x-axonn-*` headers and
`data-axonn-*` attributes are the contract with a product's own JavaScript and
stored designs, no person or model reads them, and they fall with the web-kit
plumbing change. Migrations, resource snapshots, fixtures and internal
identifiers stay under a reasoned row.

## Capabilities

### New Capabilities
<!-- None. -->

### Modified Capabilities
- `platform`: `platform/FR-083` adds the product slug and the old values it keeps
  reading.
- `deployment`: `deployment/FR-121` adds the neutral host names and their window.
- `model-access`: `model-access/FR-059` names the MCP server after the product.
- `billing`: `billing/FR-034` makes the plan file a product declaration.
- `testing`: `testing/FR-309` widens the gate; `testing/FR-919` adds the
  stale-row failure.

## Impact

- Packages: kernel, resource, web_kit, hosting, host, engine, model_access,
  billing, storage, gen, ai, payments, site, browser, observability, test_kit,
  gatehouse_openspec.
- Sibling changes hold `platform/FR-081`, `FR-082`, `testing/FR-910` to
  `FR-918`, `model-access/FR-055` to `FR-058` and `billing/FR-032`, `FR-033`, so
  these ids follow theirs.
- Products: nothing breaks at the pin bump except `seed_plans/0`, which fails
  loudly and names the key, and `mix openspec.ash.sync --check`, which reports a
  generated contract stale until the sync runs, since action descriptions lost
  their citations. Axonn's stored values do not change. Reelsberry's
  cookies, DNS labels and tool name change to its own; a signed-in session
  survives because both cookie names are read.
- Not edited: Axonn, Reelsberry.
