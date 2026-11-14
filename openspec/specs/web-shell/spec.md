# web-shell Specification

## Purpose
The screens and components the shell draws for every product, and the rules that keep shell source free of any product.

## Requirements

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

### Requirement: `web-shell/FR-401` — the studio shell names no product

The studio's product-neutral parts SHALL live under one shell namespace in
the web app: the component kit, the transcript, the run's state and its
gate, the composer, the rail, the page chrome and the canvas surface. No
compiled shell module SHALL name a product module (design, build, hosting
or the studio's product domain), a web module outside the shell, or the
admin web app. A shell module MAY name the engine's public modules, the
shared resource and tracing modules, and the web app's translation
backend. A product's routes, paths, account and organization data SHALL
reach the shell as assigns, slots or registered modules. A module that
moves into the shell SHALL leave no module under its old name.

#### Scenario: the shell compiles with no product reference {#web-shell/FR-401/S1}
- **WHEN** the atom tables of every compiled shell module are read
- **THEN** the shell holds at least twenty modules, and none of them names a product module, a web module outside the shell, or an admin web module

#### Scenario: each group's modules moved {#web-shell/FR-401/S2}
- **WHEN** one module of each moved group is looked up under its shell name and under its old name
- **THEN** each is loaded under its shell name and none is loaded under its old name

### Requirement: `web-shell/FR-402` — a product registers panes by artifact type and ask kind

A live view built on the shell SHALL declare its panes: a component module
per artifact type and per ask kind. The shell SHALL draw an artifact with
the pane registered for its type, matching a type given as an atom or as a
string, and SHALL draw an artifact with no registered pane as its generic
row carrying the type. The shell SHALL choose an ask's renderer in this
order: the ask's own declared render module, then the module registered
for its kind, then the generic surface built from the ask's declaration
(`web-shell/FR-393`). A registered or declared module SHALL draw alone,
without the generic surface around it. Registering a module that does not
export `render/1` SHALL fail the build with a message naming the module and
`render/1`.

#### Scenario: a registered pane draws its artifact {#web-shell/FR-402/S1}
- **WHEN** a pane is registered for the `report` artifact type, and an artifact of type `report` is drawn, once with the type as an atom and once as a string
- **THEN** each time the pane draws the artifact, and no generic artifact row is drawn

#### Scenario: an artifact with no pane draws as the generic row {#web-shell/FR-402/S2}
- **WHEN** an artifact of type `trace` is drawn and no pane is registered for `trace`
- **THEN** one generic artifact row is drawn carrying the type `trace`, and no registered pane is drawn

#### Scenario: an ask with no renderer draws from its declaration {#web-shell/FR-402/S3}
- **WHEN** an ask of kind `review`, presented as buttons with one action `approve`, is drawn and nothing is registered for `review`
- **THEN** the generic gate surface is drawn as buttons, with one action button for `approve`

#### Scenario: a renderer registered for the kind replaces the generic surface {#web-shell/FR-402/S4}
- **WHEN** a renderer is registered for the ask kind `review`, and an ask of kind `review` with no render module of its own is drawn
- **THEN** the registered renderer draws the ask's label, and the generic gate surface is not drawn

#### Scenario: the ask's own render module wins {#web-shell/FR-402/S5}
- **WHEN** a renderer is registered for the ask kind `review`, and an ask of kind `review` that declares its own render module is drawn
- **THEN** the ask's own module draws it, and neither the registered renderer nor the generic surface is drawn

#### Scenario: a module that cannot render refuses the build {#web-shell/FR-402/S6}
- **WHEN** a live view built on the shell registers, for an artifact type, a module with no `render/1`
- **THEN** compiling the live view fails with a message naming that module and `render/1`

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

### Requirement: `web-shell/FR-406` — the page says which pane drew it, and a missing pane is logged

In dev and test, the wrapper of a pane drawn from the registry SHALL carry
`data-pane` holding the pane module's name, and the wrapper of a media
viewer SHALL carry `data-viewer` holding the viewer's name. In prod
neither SHALL be present. An ask kind with no registered pane, and an
artifact that neither a pane nor a viewer draws, SHALL render the shell's
generic view. The shell SHALL log one warning per kind per node, naming
the kind and the view.

#### Scenario: a registered pane is named in dev {#web-shell/FR-406/S1}
- **WHEN** a gate whose ask kind has a registered pane is rendered in the test env
- **THEN** its wrapper carries `data-pane` with that pane module's name

#### Scenario: an unregistered kind renders and is logged once {#web-shell/FR-406/S2}
- **WHEN** two gates of an ask kind with no registered pane are rendered
- **THEN** both show the generic view and exactly one warning names the kind

#### Scenario: an artifact a viewer draws is not logged {#web-shell/FR-406/S3}
- **WHEN** an artifact type with no registered pane and media type `video/mp4` is rendered
- **THEN** the video viewer draws it, its wrapper carries `data-viewer`, and no warning is logged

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

### Requirement: `web-shell/FR-408` — the shell draws standard media by type when no pane claims it

The shell SHALL draw an artifact with, in order:

1. the pane its product registers for the artifact's type;
2. the shell's viewer for the artifact's media type;
3. the generic placeholder.

The shell SHALL have viewers for:

- images (`image/*`), shown at their own size with a way to see them full
  size;
- video (`video/*`) and audio (`audio/*`), with the browser's controls and
  no autoplay;
- text (`text/plain`, `text/markdown`), rendered without raw HTML;
- JSON (`application/json`), as a collapsible tree.

A media viewer SHALL read the bytes through the asset path, so seeking
fetches a range (`assets/FR-018`), never the whole object first. A viewer
whose bytes cannot be read SHALL say so in the artifact's place and leave
the rest of the run visible.

#### Scenario: a video seeks without downloading the whole file {#web-shell/FR-408/S1}
- **WHEN** a run's video artifact with no registered pane is opened and the person seeks to the middle
- **THEN** the shell draws the video viewer, and the browser requests a byte range, not the whole object

#### Scenario: a product pane wins over a viewer {#web-shell/FR-408/S2}
- **WHEN** a product registers a pane for an artifact type whose media type is `image/png`
- **THEN** the product's pane draws it and the image viewer does not

#### Scenario: Markdown with HTML renders as text {#web-shell/FR-408/S3}
- **WHEN** a Markdown artifact contains a `<script>` element
- **THEN** the viewer shows it as text, and no script runs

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

### Requirement: `web-shell/FR-410` — one router call mounts the extensions' routes

A product's router SHALL be able to mount every registered extension's
routes with one call, each at the path its extension declares. A declared
inbound webhook source with no mounted route SHALL stop the boot, naming the
source.

#### Scenario: the platform routes mount {#web-shell/FR-410/S1}
- **WHEN** a product router calls the mount once
- **THEN** sign-in, organization, invitation and inbound webhook routes answer at their declared paths

#### Scenario: an unrouted inbound source stops the boot {#web-shell/FR-410/S2}
- **WHEN** a product declares an inbound `telegram` source and its router mounts no extension routes
- **THEN** the boot stops naming `telegram`

### Requirement: `web-shell/FR-429` — a screen is an AshBackpex resource page over the product base, and a wrong one does not compile

A product screen SHALL be a module that calls `use LagrangeWeb.Screen`
with a `key`, an `area` and a `path`, and declares its resource, fields
and item actions in AshBackpex's `backpex` section. `LagrangeWeb.Screen`
SHALL be `AshBackpex.LiveResource` with the actor taken from the
product's session and no list of refused actions: creating, editing and
deleting are offered whenever the resource's policies allow them.
Compilation SHALL fail, naming the screen and the entry, when a listed
field is not on the resource, when two screens share a `key`, and when
two paths overlap.

#### Scenario: a misspelt column does not compile {#web-shell/FR-429/S1}
- **WHEN** a screen over a resource with `name` lists the field `nmae`
- **THEN** compilation fails naming the screen and `nmae`

#### Scenario: two screens on one path do not compile {#web-shell/FR-429/S2}
- **WHEN** two screens declare the path `/catalog/items`
- **THEN** compilation fails naming both screens

### Requirement: `web-shell/FR-425` — columns and fields are drawn by attribute type

A list column and a card field SHALL be drawn by AshBackpex's field
derivation from the attribute's type, with money and quantities
(`Ash.Type.Decimal`) drawn through `LagrangeWeb.Format.decimal/2` in the
reader's locale. A reference SHALL show the referenced record's title,
linking to its card when the referenced resource has a screen, and SHALL
be chosen through a picker that lists only rows the actor may read.

#### Scenario: a reference column links to its screen {#web-shell/FR-425/S1}
- **GIVEN** a screen for items whose field `unit` references a resource that has its own screen
- **WHEN** the list is drawn
- **THEN** the column shows the unit's title as a link to the unit's card

#### Scenario: the picker shows only readable rows {#web-shell/FR-425/S2}
- **GIVEN** a reference field whose resource's read policy hides some rows from the actor
- **WHEN** the actor opens the picker
- **THEN** the hidden rows are not offered

### Requirement: `web-shell/FR-426` — an action is shown by policy

A screen's item action SHALL be drawn only when `Ash.can?` answers true
for the actor and the record, and running it SHALL call that Ash action
and nothing else. An action with a confirmation SHALL ask before it runs.

#### Scenario: a refused action is not drawn {#web-shell/FR-426/S1}
- **GIVEN** a screen declaring the item action `archive`, and an actor whose policy refuses `archive`
- **WHEN** the card is drawn for that actor
- **THEN** no control with the action key `archive` is on the page

### Requirement: `web-shell/FR-427` — one router call mounts every screen and its menu entry

One router call SHALL mount the routes of every declared screen, and the
shell's navigation SHALL list each screen under its `area` with its
title, from the screen modules alone.

#### Scenario: a new screen appears without a router edit {#web-shell/FR-427/S1}
- **WHEN** a product adds a screen module and changes nothing else
- **THEN** its path answers and its title is in the navigation under its area

### Requirement: `web-shell/FR-428` — a screen leaves the template in two steps and keeps its entry

A screen SHALL be able to replace a field's drawing with its own Backpex
field module, or name its own LiveView for the whole screen. A screen with
its own LiveView SHALL keep its route, its navigation entry and its
derived surface suite.

#### Scenario: an own LiveView keeps its menu entry {#web-shell/FR-428/S1}
- **WHEN** a screen declares its own LiveView
- **THEN** its path draws that LiveView and its title is still in the navigation
