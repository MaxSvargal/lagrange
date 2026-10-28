## Why

The package boundaries do not follow the kernel and extension split in
`add-the-extension-contract`:

- `lagrange_platform` holds 332 modules: the kernel plus billing (39),
  storage and assets (34), metering (15), webhooks (15) and mailer (5).
  It depends on `lagrange_payments` only for billing and the product DSL.
- `Lagrange.Platform.Application` and the `Lagrange.Platform.Ports.*`
  modules live in `lagrange_model_access`.
- `lagrange_fonts` (7 modules) depends on `lagrange_site` (9), and only
  axonn uses either one.
- `lagrange_media` (6 modules) is used only by `lagrange_model_access`.

A product cannot leave billing out of its dependency tree, and the
package a module lives in does not say what it is.

Depends on: `add-the-extension-contract`, `register-billing-as-an-extension`,
`rename-effects-to-outbox`.

## What Changes

- **One extension per package.** Each package has the same layout:
  - `lib/lagrange/<ext>.ex` implementing `Lagrange.Extension`;
  - `lib/lagrange/<ext>/`;
  - `priv/repo/migrations`;
  - `lib/lagrange/<ext>/test_kit/` for its exported fixtures;
  - `priv/ansible/roles/<ext>` for its host part;
  - `CHANGELOG.md`, `usage-rules.md`, and a spec namespace line in its
    README.

  `mix lagrange.gen.extension` creates this layout.
- **The package table:**

  | before | modules | after | modules |
  |---|---|---|---|
  | `lagrange_platform` | 332 | `lagrange_kernel`: tenancy, accounts, operators, passkeys, mailer, outbox, metering, webhooks, product, release, helpers | about 245 |
  | | | `lagrange_billing`: billing plus `lagrange_payments` | 61 |
  | | | `lagrange_storage`: storage plus assets | 34 |
  | `lagrange_payments` | 22 | merged into `lagrange_billing` | |
  | `lagrange_model_access` | 60 | `lagrange_model_access` with `lagrange_ai` and `lagrange_media`; `Platform.*` moves to the kernel | about 66 |
  | `lagrange_ai` | 7 | merged into `lagrange_model_access` | |
  | `lagrange_media` | 6 | merged into `lagrange_model_access` | |
  | `lagrange_site` | 9 | `lagrange_site` with `lagrange_fonts` | 16 |
  | `lagrange_fonts` | 7 | merged into `lagrange_site` | |
  | (axonn hosting and routing) | about 170 files | `lagrange_hosting` (`extract-app-hosting`) | |

  Unchanged:
  - engine (386), resource (66), observability (21), admin kit (109),
    web kit (168), browser (9), canvas (5);
  - gen, app, host, the test kits and gatehouse.
- **A compatibility window.** For one pin, `lagrange_platform` stays as a
  package that depends on the kernel, billing and storage. Products change
  their deps whenever they like within that pin.

## Non-Goals

- Renaming modules. Every `Lagrange.*` module keeps its name. Only the
  package it lives in changes.
- Separate repos. The single git pin stays, as the user decided.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. Structure only. The behaviour is graded by the existing suites.

## Impact

Mix projects, `lagrange.exs` dependency lists, `api.snapshot` files (one
per package), and CHANGELOGs.

## Consumers

- axonn: uses kernel, billing, storage, model access, site, browser,
  canvas, admin kit and hosting.
- Reelsberry: uses kernel, storage and model access, and no billing.

Cost: package moves and snapshot rows that move between files. Escape
hatch: the `lagrange_platform` umbrella package for one pin.
