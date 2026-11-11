## Why

`LagrangeWeb.Screen` (`derive-screens-from-declarations`, `web-shell/FR-425`
to `FR-429`) declares a record page over a resource on AshBackpex. It has
no product user: no module in Axonn, Reelsberry, RESHER or
`examples/gatehouse_phoenix` calls `use LagrangeWeb.Screen` or
`lagrange_screens/1` (MEASURED 2026-11-11, `git grep` in each repository).
Its only callers are its own tests, the `:screen` kind of the derived
surface suites (`testing/FR-1013`) and that kind's fixture. It costs 495
lines of `lagrange_web_kit` lib, 778 lines of its tests and fixtures, 294
lines of `lagrange_test_kit_web`, and two dependencies of the web kit
(`backpex`, `ash_backpex`).

The draft that was to make every record page a screen,
`draw-every-record-page-as-a-screen`, has 0 of 7 tasks done.

The owner decided on 2026-11-11, in chat (translated from Russian; the
repository holds English only):

> "Lagrange: delete LagrangeWeb.Screen and close draw-every-record-page" → "Yes".

> "The admin and AshBackpex are used only in axonn admin; they need no
> generalizing at all. Why are there pages in the platform at all?"

## What Changes

- **The screen goes.** `LagrangeWeb.Screen` and its modules
  (`Action`, `Decimal`, `Delete`, `Dsl`, `Picker`),
  `LagrangeWeb.Shell.Router.lagrange_screens/1` with
  `LagrangeWeb.Shell.Router.Screens`, `LagrangeWeb.Shell.UI.SideNav.screen_nav/1`,
  `LagrangeWeb.Format.decimal/2`, the screen DSL document, and the web
  kit's `backpex` and `ash_backpex` dependencies are deleted, with their
  tests and fixtures.
- **The `:screen` surface kind goes.** `LagrangeWeb.Surface.Test.Screen`,
  the kind in `LagrangeWeb.Surface.Test`, its fixture product's screen,
  crates and endpoint, and `lagrange_test_kit_web`'s test dependency on
  `lagrange_web_kit` are deleted.
- **The draft closes.** `draw-every-record-page-as-a-screen` is deleted
  unstarted; this change supersedes it. `give-the-owner-every-record-it-manages`
  no longer depends on it.

## Non-Goals

- The admin console's pages (`LagrangeAdminWeb.LiveResource`, the admin
  kit's Backpex pages) and `LagrangeGen.RecordPages`. They stay here;
  `move-the-pages-out-of-the-platform` proposes moving them.
- Any product change. No product calls what this change deletes.

## Metric

- `lagrange_web_kit` lib lines for record pages: 495 today; target 0.
- Record page implementations in the platform: 3 today; target 2
  (`LagrangeAdminWeb.LiveResource`, `LagrangeGen.RecordPages`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-shell`: removes `web-shell/FR-425`, `FR-426`, `FR-427`, `FR-428`
  and `FR-429`.
- `testing`: removes `testing/FR-1013`.

## Impact

- `packages/lagrange_web_kit`: `lib/lagrange_web/screen.ex`,
  `lib/lagrange_web/screen/`, `lib/lagrange_web/shell/router/screens.ex`,
  `lib/lagrange_web/shell/router.ex`, `lib/lagrange_web/shell/ui/side_nav.ex`,
  `lib/lagrange_web/format.ex`, `mix.exs`, `config/config.exs`,
  `documentation/dsls/`, `api.snapshot`, `surface.baseline`, the gettext
  catalogues, the screen tests and fixtures, and the content security
  policy test's router.
- `packages/lagrange_test_kit_web`: `LagrangeWeb.Surface.Test` and its
  `:screen` kind, `mix.exs`, `config/config.exs`, the fixture.
- `ops/seams.exs`, `docs/agents/testing.md`, `docs/harvest/kit-vs-bare.md`.
- Open changes that name the screen or the draft:
  `give-the-owner-every-record-it-manages`, `put-the-outbox-on-oban`,
  `send-a-content-security-policy-from-the-shell`,
  `fit-every-package-under-its-complexity-ceiling`,
  `split-the-core-from-the-agent-studio`.

## Consumers

- `packages/lagrange_test_kit_web/test_kit/lagrange/test_kit/surface/test.ex`
  (`LagrangeWeb.Surface.Test`): derives suites for the API and the
  socket only. Cost: none; no product declared a screen.
- Axonn, Reelsberry: none; neither names a screen.
- RESHER: its open change `152-derive-screens-from-declarations` reads
  `LagrangeWeb.Screen` as optional and writes its own screen module
  under `lib/resher_web/screen/` when Lagrange has none (its design D1).
  Cost: RESHER takes that path. No RESHER code calls the screen today.

Escape hatch: none needed; nothing calls the screen. A product that wants one copies it from git history into its own code.
