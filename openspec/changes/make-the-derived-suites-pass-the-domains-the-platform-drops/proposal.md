## Why

`run-the-platform-domains-under-their-laws` mounts the derived suites of
every domain of a platform package's `ash_domains` through
`LagrangeTestKit.start_platform/1`. For some domains the derived examples
fail on correct behaviour (`packages/lagrange_kernel/config/test.exs:19`), because the kit cannot build the input of an
action or cell, not because the resource is wrong. Each such domain is
dropped with `domains: [except: [...]]` and a `reason:` naming this
draft, so a package never silently loses its laws (`testing/FR-1637`).

## What Changes

The kit learns to build what these domains need, domain by domain, and
each domain returns to the mount when its examples pass. The packages and
causes found so far:

- **`lagrange_kernel`**: `Lagrange.Accounts`, `Lagrange.Operators`,
  `Lagrange.Webhooks`, `Lagrange.Integrations`, `Lagrange.Metering` and
  `Lagrange.Outbox` dropped; `Lagrange.Tenancy` stays under its hand
  suites and `Lagrange.Verification` is mounted.
  - The domain suite has no generator for `Lagrange.Resource.Secrets.Encrypted`
    (`Lagrange.Webhooks.Endpoint`), and sign-in strategy actions
    (`Lagrange.Accounts.User.sign_in_with_password` and the like) fail
    with "Authentication failed" on any generated input.
  - Token actions need `jti` or `token` (`Lagrange.Accounts.Token.get_token`),
    and `confirm` needs a matching confirmation argument.
  - The access matrix reports a cell where `Ash.can?` is false and the call
    succeeded, or where `Ash.can?` is true and the call is `:not_found`
    (`Lagrange.Integrations.Connection.connections` for a member,
    `Lagrange.Outbox.SignalReceipt.prune` for a platform admin). A reader
    must decide for each whether the kit's call or the policy is wrong.
- **`lagrange_engine`**: `Lagrange.Engine` dropped (its only domain).
  - `Thread.fork`, `open` and `rename` answer forbidden for the generated
    actor and `Run.request` and `Run.admit_house` get an invalid input in
    the domain suite; `Profiles.Layer.publish` fails on a generated
    `subject` in the access matrix and `ClientError.report` is allowed to
    another tenant's actor (`packages/lagrange_engine/config/test.exs`).
- **`lagrange_observability`**: nothing dropped; `Rollup.prune` is left out
  of the access matrix (`matrix_skip`, `packages/lagrange_observability/config/test.exs`)
  because a call on the cell's one fresh row answers `:not_found`, and the
  matrix needs the engine's test glue set in the package config. The kit
  should seed a row `prune` selects and take the glue from the product.
- **`lagrange_storage`**: `Lagrange.Assets` dropped (its only domain). The
  `Asset` `reserve`, `reserve_upload`, `reserve_generated`,
  `reserve_referenced`, `reserve_design` and `confirm_upload` actions and
  `AssetTag.read` and `detach` fail in the domain suite for the generated
  actor, and two matrix cells need rows the kit cannot seed
  (`packages/lagrange_storage/config/test.exs`).
- **`lagrange_hosting`**: `Lagrange.Hosting` and `Lagrange.Hosting.Routing`
  dropped. `CrawlerFile.put` and `PageSnapshot.capture` raise because
  `Lagrange.Hosting.Routing.Targets` has no `implementation:` in the suite's
  start; the access matrix answers `{:invalid, :project_ref}` before the
  policy for `NetworkGrant.grant` and `NextStepOffer.record`, a different
  cell in each run, and has no generator for `AshSandbox.EncryptedSecret`
  (`SandboxCredential`, `packages/lagrange_hosting/config/test.exs`).

## Consumers

- Lagrange: `packages/lagrange_kernel/config/test.exs` and each package's `config/test.exs` that drops a domain name this draft in its `reason:`; the domain returns to the mount when its examples pass.
- RESHER: `packages/lagrange_test_kit/lib/lagrange_test_kit/mounted.ex` is the mount a product's own suite calls too, so a kit fix reaches its derived examples.

Cost: kit generators and matrix inputs for the dropped domains, one domain at a time.
Escape hatch: a domain that cannot be built stays dropped with its `reason:` and this draft, never silently.

## Impact

Test kit only (`packages/lagrange_test_kit`, `packages/lagrange_resource/test_kit`).
No resource changes until a cell shows a policy defect, and then that
cell's own change.

## Evidence

- 2026-12-01, lane kit-1201c (commit 1e77497157): once an unpinned member
  refusal fails instead of skipping, the hosting domain suite needs a product
  member that owns its rows (`Lagrange.Hosting.Actor.for_tenant_id/1`). With
  it, 129 cells pass; the cells the kit cannot decide are listed under
  `skip:` in the suite, each with its cause:
  - inputs the kit cannot draw: a `project_ref` naming a project (7
    actions), the on-demand idle timeout (3), a `one_of` atom, an address, a
    state transition, `hardening_available`, the setting `match:` pattern;
  - 16 reads whose drawn arguments match no seeded row;
  - 14 `missing_row` cells: Ash answers `:not_found` for an atomic update and
    `:forbidden` for a non-atomic owner check, while the kit expects one
    answer per isolation kind. On a policy-isolated resource a missing row
    should be expected to get the same answer as another tenant's row;
  - 2 `Attachment` actions (`record_start`, `record_restore`) where another
    tenant's call ends in an Ash `:rollback` error rather than a refusal: a
    possible hosting defect, to confirm before the kit learns the case.
