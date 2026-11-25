## Context

`verification/FR-1254` is conditional since SCR-006. Both conditions are
false in every app the generators write, so the requirement reaches only
products that assemble their own dependencies.

## Goals / Non-Goals

Goal: an app the generators give a database has what a verified entity
needs. Non-goal: verifying entities written before.

## Decisions

### 1. The backend task, not the new task

`mix lagrange_gen.new` writes an app with no database, whose first Ash
dependency arrives with `LagrangeGen.Backend.edits/3`. Vendoring there
adds `lagrange_resource` exactly where `ash` and `ash_postgres` already
are, so a site with no data pays nothing. Alternative: vendor it in every
app at `new`. Rejected: it makes a static site compile Ash.

### 2. `lib` and `test_kit`, in the test environment

The vendored set of `lagrange_gen.new` copies `lib` and `priv`. The kit
and `Lagrange.Examples` are in `test_kit/`, compiled only when the
package's environment is `:test`, so the dependency is
`{:lagrange_resource, path: "vendor/lagrange_resource", env: Mix.env()}`,
as each framework package writes it.

### 3. A product module over the visitor

`tenant/1` answers one fresh id, since a plain app's rows have no tenant
and Ash ignores the tenant of a resource without multitenancy.
`actor_kinds/0` is `[:visitor]`, `member/0` is `:visitor`, `scope/2`
answers the map an action takes, and `sandbox/1` checks the app's repo
out. An app with organizations gets the same file over
`LagrangeGen.Accounts`' organization, member and roles.

### 4. An app generated before

`mix lagrange_gen.upgrade` writes both once, and never over a file a
person edited.

## Evidence

- `packages/lagrange_gen/lib/mix/tasks/lagrange_gen.new.ex:69`: the four
  vendored packages; `lagrange_resource` is not one.
- `packages/lagrange_gen/lib/mix/tasks/lagrange_gen.new.ex:74` to `:76`:
  each package's `lib` and `priv`, not `test_kit`.
- `packages/lagrange_resource/mix.exs:31`: `test_kit` compiles in `:test`.
- `packages/lagrange_resource/test_kit/lagrange/test_kit/examples/product.ex:108`:
  the error an app with no product module gets.
- `packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.entity.ex:49`: a
  row's owner is `visitor_id`; there is no tenant and no actor.
- `packages/lagrange_test_kit/lib/mix/tasks/lagrange_test_kit.inventory.ex:59`:
  a kit covers a resource by its extension, so an entity with no section
  lists no fact and the inventory in gate mode passes it.
- MEASURED 2026-11-25 on 130 at the base of this draft: `lagrange_resource`
  is 134 files, 14,055 lines and 479,416 bytes under `lib` and `test_kit`;
  the four vendored packages' `lib` are 2,582,491 bytes. An entity
  generated into an app with both conditions met ran its 29 derived tests
  green over seven field types (`derive-verification-from-declarations`,
  task 7.3).

## Risks / Trade-offs

- A longer first compile of a generated app. Measured by task 2.2 before
  the change lands, against the open question.
- A vendored copy ages. `platform/FR-015` already upgrades the others at
  the app's next build.
