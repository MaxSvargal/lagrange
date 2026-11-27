## Why

The admin pages lists two ways:

- a tenant's sections read Ash keyset pages and take `more?` from Ash (`packages/lagrange_admin_kit/lib/lagrange_admin_web/live/tenant_live/page.ex:127-145`);
- a run's events count rows by hand on a `seq` cursor and offer more whenever a page came back full (`packages/lagrange_admin_kit/lib/lagrange_admin_web/live/run_live/page.ex:231-248`).

The run page's rule is wrong at a boundary. A run with exactly 200 or 400 events shows `#more-events`, and pressing it loads nothing and then hides the button. `RunEvent`'s `:read` has no pagination (`packages/lagrange_engine/lib/lagrange/engine/run_event.ex:251-254`), which is why the page counts for itself.

## What Changes

- `RunEvent`'s `:read` takes `pagination keyset?: true, required?: false`. A read without `page:` is unchanged.
- `LagrangeAdminWeb.Pager.read/4` reads one keyset page of a query for an actor and answers `%{rows: rows, next: cursor_or_nil, error: message_or_nil}`, logging and answering an error instead of raising. It is the tenant page's `page/3`, moved.
- The tenant page and the run page call it. The run page streams `rows` and offers `#more-events` only while `next` is set.

## Non-Goals

- The Backpex resource indexes, which page through Backpex.
- Page sizes: 20 per tenant section and 200 events stay.

## Impact

- `packages/lagrange_engine/lib/lagrange/engine/run_event.ex`: the `:read` pagination.
- `packages/lagrange_admin_kit/lib/lagrange_admin_web/pager.ex`: new.
- `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/tenant_live/page.ex` and `run_live/page.ex`.
- `packages/lagrange_admin_kit/test/promoted/polish_the_admin_console/run_page_test.exs` and a tenant section case.

## Consumers

- RESHER: its operators read runs in the admin mounted through `config/config.exs`; a run of exactly 200 events no longer offers more.
  Cost: none, no call change. A product read of `RunEvent` without `page:` is unchanged.
  Escape hatch: none needed.
- Axonn: the same pages, the same change.
  Cost: none.
  Escape hatch: none needed.
