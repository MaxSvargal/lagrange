## MODIFIED Requirements

### Requirement: `web-shell/FR-393` — one component draws every gate's ask

`<.gate ask={@ask} />` (`LagrangeWeb.Shell.Gate`) SHALL draw an
`%Lagrange.Engine.Gate.Ask{}` as its `as` says:
- `:modal`: a modal dialog holding a form with one field per input and
  choice, then one button per action;
- `:choice`: each option of its choice with its label and preview, then
  the buttons;
- `:inline`: the same form in the flow of the page, without a dialog;
- `:buttons`: the buttons alone.

A field SHALL show its label and start at its default; a field's control
SHALL follow its type and constraints (a number within its bounds, text
within its length, one or several options). Each button SHALL submit its
action by name and carry its style. When the last answer was refused, the
component SHALL show each `InvalidAnswer` message beside its field (an
`:action` message above the buttons) and keep what the person typed.

An Ask naming a `render` module SHALL be drawn by that module's
`render/1`, given the same assigns, and the generic surface SHALL draw
nothing of its own.

A hand-written gate surface SHALL be deleted once its gate is drawn by the
component and nothing names it.

The handles a test or a stylesheet reads: `data-part="gate"` with
`data-as` on the root; `data-part="gate-field"` with `data-field` on each
field; `data-part="gate-option"` with `data-option` on each option;
`data-part="gate-action"` with `data-action` and `data-style` on each
button; `data-part="gate-error"` with `data-field` on each message.

#### Scenario: a modal draws its fields at their defaults and a button per action {#web-shell/FR-393/S1}
- **WHEN** the component draws a modal Ask with an integer input `copies` (1 to 5, default 1), a text input `note` (default "hello") and actions `approve` (primary) and `discard` (danger)
- **THEN** a dialog holds a `copies` number field with value 1, min 1 and max 5, a `note` field with value "hello", and two buttons submitting `approve` and `discard` with their styles

#### Scenario: a choice draws every option with its preview {#web-shell/FR-393/S2}
- **WHEN** the component draws a choice Ask whose `variant` choice offers two options, one with a preview image
- **THEN** both options are drawn with their labels, the preview is drawn as an image of that source, and the action buttons follow

#### Scenario: a refused answer shows its messages beside the fields {#web-shell/FR-393/S3}
- **WHEN** the component draws a modal Ask with the person's `copies` "9" and an `InvalidAnswer` whose error on `copies` reads "must be at most 5"
- **THEN** "must be at most 5" is drawn as the `copies` field's error and the field still holds 9

#### Scenario: a product's render module replaces the generic surface {#web-shell/FR-393/S4}
- **WHEN** the component draws an Ask naming a render module
- **THEN** the module's markup is drawn and no generic gate surface is

#### Scenario: the page question has no hand-written surface left {#web-shell/FR-393/S5}
- **WHEN** the web application's modules are loaded
- **THEN** none of `AxonnWeb.Live.Studio.PageCollectionPane`, `AxonnWeb.Components.Studio.PageCollection` and its `Presenter` exists

### Requirement: `web-shell/FR-405` — a shell view declares its panes in a callback

A LiveView that uses `LagrangeWeb.Shell.Live` SHALL declare its panes by
defining `panes/0`, returning `[artifacts: map, asks: map]`. The shell
SHALL validate the result after the module compiles and SHALL fail the
compile naming any module that is not loaded or does not export
`render/1`. `LagrangeWeb.Shell.Live` SHALL NOT evaluate quoted options at
compile time.

#### Scenario: a pane that cannot render fails the compile {#web-shell/FR-405/S1}
- **WHEN** a view's `panes/0` names a module with no `render/1` for an ask kind
- **THEN** compiling the view fails with an error naming that module and the kind

#### Scenario: the studio's panes come from its callback {#web-shell/FR-405/S2}
- **WHEN** the studio LiveView is mounted
- **THEN** its `panes` assign equals the registry built from its `panes/0`

### Requirement: `web-shell/FR-407` — shell source text names no product

No file under `packages/lagrange_web_kit/lib/lagrange_web/shell/` SHALL name a product
module (`Axonn.Design`, `Axonn.Build`, `Axonn.Hosting`, `Axonn.Studio`,
`AxonnWeb.Components.Studio` or a module under them) anywhere in its text,
docs and comments included. `mix lint.comments` SHALL report each match
with its file and line.

#### Scenario: a product name in a shell moduledoc fails the lint {#web-shell/FR-407/S1}
- **WHEN** a shell module's `@moduledoc` mentions `Axonn.Design.Variant`
- **THEN** `mix lint.comments` fails naming that file, line and module

#### Scenario: the shell's text is clean {#web-shell/FR-407/S2}
- **WHEN** the lint reads every file under the shell
- **THEN** it reports no product name
