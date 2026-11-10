## Why

VetinOS `axonn/yura` BUG-077 and `axonn/slava-ux-mvp` BUG-056. The owner ruled that Lagrange holds only what products share, never a product's UI, so Axonn now draws its own sidebar (Axonn change `take-the-sidebar-by-day-from-the-kit`). The kit layout drew the rail's reopen and phone-menu controls from `LagrangeWeb.Shell.Rail` itself, so a product with its own rail could not supply them.

## What Changes

- `LagrangeWeb.Shell.Layout` takes two optional slots, `rail_expand` and `rail_overlay`. When given they replace the kit's `Rail.rail_expand_trigger/1` and `Rail.rail_overlay_trigger/1`; when absent the layout renders the kit's, so other products are unchanged.

## Non-Goals

- Removing the kit rail.

## Follow-up

- Once no product uses `LagrangeWeb.Shell.Rail`, `Rail.Archive`, `Rail.Changes`, `Rail.Presenter` and `Live.RailPane`, remove them. Axonn already stopped using the first and the presenter; it still uses `Rail.Archive`, `Rail.Changes` and `Live.RailPane`.

## Impact

`packages/lagrange_web_kit/lib/lagrange_web/shell/layout.ex`.
