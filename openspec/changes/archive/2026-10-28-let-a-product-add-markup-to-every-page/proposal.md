## Why

axonn added a Yandex Metrika counter to the framework's shared root layout,
so every product built on Lagrange would load axonn's counter. A product
needs its own page snippets, such as an analytics counter, without the
framework's layout carrying them.

## What Changes

- `web-shell/FR-409`: `root_extras: {module, function}` under
  `config :lagrange_platform, Lagrange.Platform` names a function component
  the root layout renders first in `<body>`. With no setting, the layout
  renders nothing extra.
- `Lagrange.Platform.Config.root_extras/0` reads the setting.

## Non-Goals

- Consent, content security policy or third-party fetch rules for what the
  component renders: the product owns its markup.
- Slots in `<head>`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-shell`: adds `web-shell/FR-409`.

## Impact

`packages/lagrange_platform/lib/lagrange/platform_config.ex`,
`packages/lagrange_web_kit/lib/lagrange_web/components/layouts.ex` and
`layouts/root.html.heex`. axonn names `AxonnWeb.Metrika` there.
