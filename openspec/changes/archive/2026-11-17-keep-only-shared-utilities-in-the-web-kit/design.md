## Context

The kit's modules, sorted by what they do (the inventory is in the Axonn
change `take-the-studio-shell-into-axonn`, design, Inventory):

- **Draws or words** (moves): `Shell.UI.*`, `CoreComponents`, `Layout`,
  `Header`, `Composer`, `Transcript`, `TranscriptPane` and `TurnBody`,
  `Rail` with its archive and presenter, `Gate` and its fields, `Guide`,
  `Chat`, `Canvas` and `AgentCursors`, `CapabilityTier`, `BudgetGate`,
  `Settings*`, `Wording`, `Vocabulary`, `Waiting`, `Suggestions`,
  `Steps`, `Results`, `Viewers.*`, the mention and slash menus,
  `MessageAttachments`, `Landing.ProjectArrangement`, `WorkspaceViews`,
  `ResizeHandle`, `Artifact`, the render half of `Plan`, and the
  transcript's streaming helpers (`TranscriptPane.Feed`, `PartialJson`,
  `PartialMarkdown`, `WordSpans`), whose only caller moved.
- **Mechanism** (stays): `Shell.Router`, `Shell.Hooks`,
  `Shell.Live.RunFeed`, `Canvas.Presenter`,
  `Draft`, the plugs, the auth logic, the API, download and internal
  endpoint controllers.
- **Registry** (deleted): `Shell.Live`, `Pane`, `Panes`.
- **Field primitives** (stay, allowlisted with the generic screens):
  `Shell.UI` reduced to its `:component` macro, `UI.Button`, `Form`, `Input`,
  `Label`, `Helpers`, and `CoreComponents` (`flash`, `icon`, `show`, `hide`,
  `translate_error`). The sign-in, reset, organization, invitation and
  passkey screens draw with them; they leave with
  `take-the-sign-in-screens-into-the-product`. `html_helpers/0` imports
  none of them: `Layouts` and each screen import what they draw.
- **Moved after all**: `Plan`, `State`, `Transcript.Presenter` and
  `Live.CapabilityTier` go whole. Their only callers moved, and Reelsberry
  and RESHER name none of them, so a kept fold would have no caller.
- `Shell.Draft` hosts the `.Draft` colocated hook its `field/2` names
  (`LagrangeWeb.Shell.Draft.Draft`), since `PasskeysLive` keeps a draft
  field after `Shell.Layout` goes.
- **Generic screens** (stay, allowlisted): identity and reset forms,
  passkeys, the organization and invitation pages, the auth layouts.

Reelsberry's uses are all in the mechanism list except `CapabilityTier`
(one call). RESHER uses none.

## Goals / Non-Goals

**Goals:** after this change, a product adds or rewords a screen without
touching Lagrange; the kit's text holds no user-facing string outside the
allowlist; a product reads the kit as a library of functions and plugs.

**Non-Goals:** see proposal.md.

## Decisions

### D1. Library, not frame

The kit exports functions, plugs, hooks and presenters, and the product's
LiveView calls them. The alternative, a shell page with registered panes
(today's `Shell.Live` and `Panes`), puts the page's structure in Lagrange,
so every layout change is a pane-registry feature. Axonn registers all of
today's panes itself and Reelsberry registers none, so the registry
serves one product and costs the indirection `FR-402`..`FR-406` describe.

### D2. A presenter returns data, never markup

What stays may shape data for a screen (`Transcript.Presenter` turns
events into turns, `Canvas.Presenter` turns a design into frames), and a
product draws the result. A presenter that needs a sentence returns a key
or a tagged tuple, and the product words it.

### D3. Order: Axonn takes first, the kit deletes second

1. Axonn copies the visual modules into `AxonnWeb.Shell.*` and switches
   its calls (`take-the-studio-shell-into-axonn`), still on today's pin.
2. This change deletes them here, renames the utilities and adds the gate.
3. Axonn bumps its pin and runs the upgrade.

Each step leaves both repositories green. Reelsberry stays on its pin.

### D4. The renames go through the upgrader

`Lagrange.Product.Upgrade` already rewrites module references for earlier
renames. One step maps each old utility name to its new one, rewriting
`alias`, `use`, `import` and qualified calls in `lib/` and `test/`. Old
names are not kept as aliases. The upgrade does the work, and an alias
would leave two names to read.

### D5. The gate is a source rule with an allowlist

A new `Ops.Gates.SourceRules.WebKitDrawsNothing` built with
`Gatehouse.SourceRules.forbids/4` (as `HostPackage` is) matches `~H`,
`embed_templates`, and `gettext(`/`dgettext(`/`ngettext(` under
`packages/lagrange_web_kit/lib`, plus any `.heex` file there. Its
allowlist is a module attribute of `{glob, change}` rows. The
`errors` domain's lookups (`LagrangeWeb.Api.Errors`, `LagrangeWeb.Api.Actions`,
`LagrangeWeb.Shell.Declarations`) are rows naming
`ship-russian-translations-as-a-locale-package`; the sign-in screens are
rows naming `take-the-sign-in-screens-into-the-product`.

Decided while applying: no change named `take-the-sign-in-screens-into-the-product`
exists, and the sign-in, account, invitation, organization and error
screens are ones every product serves. Their rows say `shared:` and why,
as do the field primitives they draw with. The rule is two `only_in`
rules, one over `.ex` with the heredoc and comments blanked, one over
`.heex`, each with `exact: true` so a row whose file stops matching fails.

`OldNames` does not gain the old utility names: it checks for `axonn`,
and a reintroduced `LagrangeWeb.Shell.Router` names no module, so the
compiler refuses it.

### D6. The kit's catalogues shrink by script

`msggrep --location` keeps the `default` msgids still referenced from a
remaining file; the `studio` and `vocabulary` domains are deleted whole.
`mix gettext.extract --check-up-to-date` proves the remaining `.pot`
matches the source.

### Reuse record

| Candidate | Adopted? | Why |
|---|---|---|
| `Gatehouse.SourceRules.forbids/4` (`HostPackage`, `OldNames`) | yes | Same shape of rule: a pattern over a glob, with file and line. |
| `Lagrange.Product.Upgrade` | yes | Already renames module references for products (D4). |
| `msggrep`/`msgcat` (gettext tools) | yes | Split and merge catalogues without hand edits (D6). |
| Phoenix `Phoenix.Component` slots for the product to fill | no | Keeps the page in Lagrange (D1). |
| Hooks per wording (`let-the-product-word-the-shell`) | no | Hooks exist only because the kit draws; once the product draws, they have no caller. |
| Keep the moved modules as a separate `lagrange_studio_kit` package | no | It would be Axonn's interface with a platform name, and still a pin bump per change. |

### Enforcement

`web-shell/FR-444` is enforced by the `source_rules` step (D5).
`web-shell/FR-445` is enforced by the upgrade's test and by
`OldNames` gaining the old utility names, so a reintroduced `Shell.Router`
fails.

## Risks / Trade-offs

- [Axonn's pin bump deletes code it still calls] → D3: Axonn switches first
  on the old pin; the pin bump only drops dead modules and renames.
- [Reelsberry's `CapabilityTier` call] → The rewrite drops it, or it copies
  the 40-line component. Its pin stays put until then.
- [Colocated hooks in the moved components register under the kit's
  module names] → Axonn renames them with the modules; the kit's
  `assets/js` index loses their entries. The Axonn change's browser test
  of the composer and transcript covers it.

## Migration Plan

D3's three steps. Rollback: Axonn pins the commit before step 2.
