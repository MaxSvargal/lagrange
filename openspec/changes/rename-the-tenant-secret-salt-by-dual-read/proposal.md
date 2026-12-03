## Why

Every tenant application's `secret_key_base` is an HMAC of its database
secret under the label `"axonn secret_key_base " <> database`. The label
names a product inside a package, and it cannot simply be renamed: the
derived value signs every session cookie and token of every deployed
tenant site, so a new label logs out every visitor of every site at
once.

Axonn's draft `hold-the-core-to-its-fitness-gates` (task 0.1, its D2
part 3, `axonn@f3157eb6e:openspec/changes/hold-the-core-to-its-fitness-gates/design.md:41`) asks for the rename with a migration; `keep-the-core-compact`
D4 decided a dual read, and its task 4.6 names this follow-up.

## What Changes

- **A recorded label (`sandbox/FR-1577`).** `hosting_credentials` gains
  `secret_label`. A credential issued after this change records the
  neutral label `secret_key_base `; a migration records the old label on
  every existing row. `Credentials.secret_key_base/1` derives with the
  credential's recorded label.
- **No visitor logged out.** An existing credential keeps its label, so
  its derived key does not change. It moves to the neutral label only
  when its credential is reissued, which already changes the key.
- **The old literal in one place.** The old label lives only in the
  migration and one module attribute read for legacy rows, under the
  `persisted:` baseline row that already covers it.

## Non-Goals

- Forcing every tenant onto the new label now (design, Open questions).
- Any other name in `credentials.ex`: `deliver-tenant-apps-the-standard-variable-names`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: `sandbox/FR-1577`.

## Consumers

- Axonn: `apps/axonn_sites/priv/templates/app/runtime.exs.eex` reads the
  derived `secret_key_base` (D2 part 3 of its draft
  hold-the-core-to-its-fitness-gates);
  its apps see no change.
- Tenant site visitors: their sessions survive the platform update.

Cost: one attribute, one migration, one function argument.
Escape hatch: a credential reissue moves a tenant to the new label.

## Impact

- `packages/lagrange_hosting/lib/lagrange/hosting/sandbox_credential.ex`,
  `packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex`, a
  migration under `packages/lagrange_hosting/priv`, and the row in
  `ops/baselines/old_names.tsv`.

## Evidence

Read on Lagrange 46282fbd4c and Axonn `deploy-axonn-with-the-framework-scripts`, 2026-12-03.

| What | Where |
|---|---|
| The label | `packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:298` |
| Its baseline row | `ops/baselines/old_names.tsv:98` (`persisted: the HMAC label ... rotates every sandbox's sessions`) |
| Credentials are rows, newest wins | `packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:105` to `:110` |
| Axonn asks for the rename | `axonn@f3157eb6e:openspec/changes/hold-the-core-to-its-fitness-gates/design.md:41` to `:44` |
| Lagrange decided a dual read | `openspec/changes/keep-the-core-compact/design.md` D4, `openspec/changes/keep-the-core-compact/tasks.md:55` |
