## Why

`lagrange_web_kit` (`packages/lagrange_web_kit/lib/lagrange_web/shell/`)
draws and words Axonn's studio: the shell's components,
the composer, transcript, rail, gates, settings and viewers, with about 500
English msgids and their Russian translations. Every Axonn screen or
wording change is a Lagrange change and a pin bump, and adding a language
to Axonn (Chinese) means translating Lagrange. Reelsberry uses none of the
screens, only the kit's utilities, and RESHER uses no `LagrangeWeb` module
at all. The kit holds one product's interface.

The boundary this change draws: **Lagrange holds mechanism, the product
holds what a person sees and reads.** The kit keeps what every product
can reuse without changing its look or words (routing, live hooks, the run
feed, streaming parsers, state folds, presenters that return data, plugs,
auth logic, the API and download controllers). Everything that renders
markup or carries a user-facing string moves to the product that draws it.

## What Changes

- **BREAKING** The kit's visual modules move to Axonn
  (`take-the-studio-shell-into-axonn` in Axonn) and are deleted here once
  Axonn's pin no longer needs them: `LagrangeWeb.Shell.UI.*`, the core
  components, layout, header, composer, transcript and its pane, rail,
  gates, guide, settings, viewers, menus, waiting, suggestions, steps,
  results, canvas and cursors, the visual half of `Plan`, and the
  `studio` and `vocabulary` gettext domains with the strings only they use.
- **BREAKING** The pane registry (`LagrangeWeb.Shell.Live`, `Pane`,
  `Panes`) is deleted. A product's LiveView owns its page and calls the
  utilities directly; there is no shell page to register into.
- **BREAKING** The utilities are named by their job rather than by
  "Shell": `LagrangeWeb.Shell.Router` → `LagrangeWeb.Router`,
  `LagrangeWeb.Shell.Hooks` → `LagrangeWeb.Hooks`,
  `LagrangeWeb.Shell.Live.RunFeed` → `LagrangeWeb.RunFeed`, the parsers
  under `LagrangeWeb.Streaming`. `mix lagrange.upgrade` renames the
  references in a product.
- **A gate keeps it that way.** A source rule refuses `~H`, `.heex`
  templates and gettext calls under `packages/lagrange_web_kit/lib`,
  except for the files on its allowlist, each with the change that
  empties it.
- The sign-in, passkey and organization screens stay for now, on that
  allowlist. They are generic and every product needs them, but they are
  still a look and words. Their move is the follow-up
  `take-the-sign-in-screens-into-the-product`.
- This change supersedes `let-the-product-word-the-shell` and the visual
  requirements of `drop-the-axonn-defaults-from-the-shell` (`FR-413`,
  `FR-414`, `FR-415`, `FR-418`): a product that owns its screens words
  them without hooks. The non-visual part of
  `drop-the-axonn-defaults-from-the-shell` (the engine's run-event kinds,
  the kit's event and header names, the edge's serving path) still stands.

## Non-Goals

- Redrawing anything. Code moves as it is; Axonn merges its two kits later.
- The sign-in and organization screens (the follow-up above).
- The `errors` domain and the kernel's mail templates. They stay in
  English in Lagrange and a product translates them in its own
  catalogues (`ship-russian-translations-as-a-locale-package`).
- A generator for a product's studio. Reelsberry is rewriting its UI, and
  RESHER draws none.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-shell`: removes the studio shell's visual requirements
  (`FR-393`, `FR-401`, `FR-402`, `FR-405`..`FR-409`, `FR-440`, `FR-441`),
  keeps `FR-410`, and adds `FR-444` (the kit draws and words nothing) and
  `FR-445` (utilities are named by their job, and the upgrade renames them).

## Impact

- `packages/lagrange_web_kit/lib/lagrange_web/shell/**`: visual modules
  deleted, utilities renamed and moved out of `shell/`.
- `packages/lagrange_web_kit/priv/gettext`: the `studio` and `vocabulary`
  domains and the `default` msgids only the moved modules use are deleted.
- `packages/lagrange_web_kit/assets`: the colocated hooks of the moved
  components go with them.
- `packages/lagrange_kernel`: an upgrade step in `Lagrange.Product.Upgrade`
  for the renames.
- `ops/lib/gates/source_rules/`: a new rule, listed in `.gatehouse.exs`.
- `openspec/changes/let-the-product-word-the-shell`: deleted as superseded.

## Consumers

- Axonn: takes the visual modules first (`take-the-studio-shell-into-axonn`),
  then bumps its pin and runs the upgrade; it keeps
  `packages/lagrange_web_kit/lib/lagrange_web/run_feed.ex` and the kit's
  hooks and router.
- Reelsberry: uses `RunFeed`, `Hooks`, `Router`, `CapabilityTier` and the
  plugs and controllers. It stays on its pin until its UI rewrite, then
  runs the upgrade. `CapabilityTier` moves to Axonn, and Reelsberry's one
  use takes a copy or its rewrite drops it.
- RESHER: none.

Cost: every product owns its studio's markup and words. That is the point.
Escape hatch: a product that wants Axonn's look copies the modules out of
Axonn at a commit. Nothing in Lagrange depends on them.
