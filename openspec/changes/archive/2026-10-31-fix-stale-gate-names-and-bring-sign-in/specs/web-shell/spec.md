## MODIFIED Requirements

### Requirement: `web-shell/FR-407` — shell source text names no product

No file under `packages/lagrange_web_kit/lib/lagrange_web/shell/` SHALL name a product
module (`Axonn.Design`, `Axonn.Build`, `Axonn.Hosting`, `Axonn.Studio`,
`AxonnWeb.Components.Studio` or a module under them) anywhere in its text,
docs and comments included. The `old_names` rule of the `source_rules` step SHALL report
each match with its file and line.

#### Scenario: a product name in a shell moduledoc fails the lint {#web-shell/FR-407/S1}
- **WHEN** a shell module's `@moduledoc` mentions `Axonn.Design.Variant`
- **THEN** the `old_names` rule fails naming that file and line

#### Scenario: the shell's text is clean {#web-shell/FR-407/S2}
- **WHEN** the lint reads every file under the shell
- **THEN** it reports no product name
