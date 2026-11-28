## Why

Every hand-written admin page opens its render with the same seven attributes to `Layouts.admin` (`packages/lagrange_admin_kit/lib/lagrange_admin_web/components/layouts.ex:12`). The call appears 25 times in `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/`:

- each passes `socket`, `flash`, `live_resource={nil}`, `sidebar_open`, `preferences_manifest` and `current_url`;
- 20 pass `fluid?={false}` and 5 pass `fluid?={true}` (the agent matrix and the four atlas pages);
- 12 pass `step_up={assigns[:step_up]}` (`packages/lagrange_admin_kit/lib/lagrange_admin_web/live/passkeys_live.ex` among them). The other 13 cannot show the step-up prompt that `LagrangeAdminWeb.ScreenGuard.ask_step_up/3` assigns.

The values come from the `:operator` live session (`packages/lagrange_admin_kit/lib/lagrange_admin_web/routes.ex:70-75`). A new page copies the block, and a copy that leaves out `step_up` asks an operator to step up and shows nothing.

## What Changes

- `LagrangeAdminWeb.Layouts.admin_page/1` takes `socket`, `flash`, `sidebar_open`, `preferences_manifest` and `current_url` (required), `fluid?` (default `false`) and `step_up` (default `nil`), and renders `LagrangeAdminWeb.AdminLayout.admin/1` with `live_resource` set to `nil`.
- The 25 hand-written pages call `<Layouts.admin_page>`. Each passes `step_up={assigns[:step_up]}`, so a step-up asked on any page is shown.
- `Layouts.admin/1` stays for the Backpex resources, which name `{LagrangeAdminWeb.AdminLayout, :admin}` as their layout.

## Non-Goals

- The Backpex resources' layout and the shell's markup.
- The two content security policies, owned by `send-a-content-security-policy-from-the-shell`.

## Impact

- `packages/lagrange_admin_kit/lib/lagrange_admin_web/components/layouts.ex`: `admin_page/1`.
- The 25 LiveViews under `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/` that call `Layouts.admin`.
- A new test, `packages/lagrange_admin_kit/test/lagrange_admin_web/components/admin_page_test.exs`.

## Consumers

- RESHER: mounts the admin through `config/config.exs`; its operators see the same pages.
  Cost: none, no call change.
  Escape hatch: none needed.
- Axonn: mounts the admin the same way; the same pages.
  Cost: none.
  Escape hatch: none needed.
