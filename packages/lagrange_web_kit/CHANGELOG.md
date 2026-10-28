# Changelog

## Unreleased

- `LagrangeWeb.Shell.Router.lagrange_routes/1` mounts the inbound webhook,
  sign-in, organization and invitation routes and each registered
  extension's `routes/0` with one call (`web-shell/FR-410`).

## 0.1.0

### Breaking

- `LagrangeWeb.Telemetry`, with `metrics/0` and `start_link/1`, is gone: the
  product owns its telemetry module, and the kit's events are `[:lagrange, ...]`
  (`platform/FR-057`).
- `LagrangeWeb.Shell.Rail.rail_sheet_toggle/1` is `rail_sheet_toggles/1`: the
  phone menu bar's Chat and History items, taking `item_class` (`studio/FR-532`).
- `LagrangeWeb.Shell.Rail.Presenter.recent_sessions/2` and
  `session_count_label/1` are gone with the landing index (`studio/FR-550`).
