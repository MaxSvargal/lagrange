## Why

`verification/FR-1254` gives a generated entity its `verification` section,
companions and laws only where the app depends on `lagrange_resource` and
its config names a product module
(`packages/lagrange_gen/lib/lagrange_gen/verified.ex:20`). No generated app
does either. `mix lagrange_gen.new` vendors `lagrange_app`, `lagrange_gen`,
`lagrange_test_kit` and `gatehouse`
(`packages/lagrange_gen/lib/mix/tasks/lagrange_gen.new.ex:70`), and a
product module is asked for by name in the app's config
(`packages/lagrange_resource/test_kit/lagrange/test_kit/examples/product.ex:108`),
which nothing writes. So the generator's own apps are the ones whose
entities stay unverified, and the person building on one writes by hand
the tests the platform derives for every other product.

SCR-006 of `derive-verification-from-declarations` left the decision to
this change.

## What Changes

- **An app that stores data vendors the package (`verification/FR-1420`).**
  `mix lagrange_gen.gen.backend` writes `lagrange_resource`'s `lib` and
  `test_kit` under `vendor/` and names it in `mix.exs`, with the repo, the
  domain and the sandbox it already writes. An app with no database gets
  nothing: it has no resource to verify.
- **A plain app gets a product module (`verification/FR-1421`).** The same
  task writes `test/support/examples_product.ex` and names it under
  `examples_product:`. Its one tenant is the app itself and its one actor
  kind is the visitor, since a plain app's rows carry a `visitor_id` and no
  tenant (`packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.entity.ex:49`).
  An app with organizations gets one over its organizations and roles.

With both, `verification/FR-1254` applies to every app the generators give
a database, with no edit of it.

## Non-Goals

- The entities an app has before the upgrade. They stay as they are; a
  person adds the section where they want it.
- `lagrange_kernel` in a generated app. The product module needs none of it.
- The base template's gates (`run-lagrange-on-the-framework-preset`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1420`, `verification/FR-1421` (added).

## Impact

- `lagrange_gen`: `LagrangeGen.Backend` (the dependency, the config and the
  vendored files), `LagrangeGen.Accounts` (the organizations' product
  module), the goldens that print a backend, and `mix lagrange_gen.upgrade`
  for an app generated before.
- No change in `lagrange_resource`.

## Consumers

- A person whose app Lagrange generated from `packages/lagrange_gen/priv/base/mix.exs.eex`: the next entity they generate is verified from its first commit.
  Cost: one more vendored package (134 files, 479 KB of source beside 2.6 MB today) and its compile.
  Escape hatch: removing the dependency and the config line returns the generator to the plain form.
- RESHER, Reelsberry and Axonn: none; each depends on `lagrange_resource` and names its product module.
  Cost: none.
  Escape hatch: none needed.

## Open Questions

- Whether a person building a small site wants the package at all. The
  recommendation is yes for an app with a database and no for one without,
  because the cost is build time and the benefit is that a wrong rule in
  their data is caught before they see it. A person decides.
