## ADDED Requirements

### Requirement: `web-shell/FR-409` — a product adds its own markup to every page

The root layout SHALL render, first in `<body>`, the function component that
`root_extras: {module, function}` names under
`config :lagrange_platform, Lagrange.Platform`, called with the layout's
assigns. With no `root_extras` set, the layout SHALL render nothing before
the page.

#### Scenario: the configured component renders first {#web-shell/FR-409/S1}
- **WHEN** a product sets `root_extras: {MyAppWeb.Analytics, :counter}` and a page renders
- **THEN** the body holds the component's markup first, then the page

#### Scenario: no setting, nothing extra {#web-shell/FR-409/S2}
- **WHEN** a product sets no `root_extras` and a page renders
- **THEN** the body holds only the page
