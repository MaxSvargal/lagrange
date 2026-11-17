## REMOVED Requirements

### Requirement: `web-shell/FR-393` — one component draws every gate's ask

**Reason**: A gate's ask is drawn by the product that words it; the kit no longer draws anything (`web-shell/FR-444`).

**Migration**: Axonn's studio-shell spec carries it as studio FR-1092 (`take-the-studio-shell-into-axonn`).

### Requirement: `web-shell/FR-401` — the studio shell names no product

**Reason**: There is no studio shell in the kit to name a product; `web-shell/FR-444` keeps the kit free of screens and words.

**Migration**: Nothing to migrate.

### Requirement: `web-shell/FR-402` — a product registers panes by artifact type and ask kind

**Reason**: The pane registry is deleted; a product's LiveView owns its page.

**Migration**: Axonn calls its own components by artifact type (`take-the-studio-shell-into-axonn`).

### Requirement: `web-shell/FR-405` — a shell view declares its panes in a callback

**Reason**: The pane registry is deleted.

**Migration**: Axonn's studio LiveView renders its panes directly.

### Requirement: `web-shell/FR-406` — the page says which pane drew it, and a missing pane is logged

**Reason**: The pane registry is deleted.

**Migration**: Axonn's studio-shell spec carries the logging of an unknown artifact type as studio FR-1093.

### Requirement: `web-shell/FR-407` — shell source text names no product

**Reason**: Superseded by `web-shell/FR-444`, which keeps every file of the kit free of screens and words.

**Migration**: The `old_names` rule's shell path is dropped with the directory.

### Requirement: `web-shell/FR-408` — the shell draws standard media by type when no pane claims it

**Reason**: The viewers are drawn by the product.

**Migration**: Axonn's studio-shell spec carries it as studio FR-1094.

### Requirement: `web-shell/FR-409` — a product adds its own markup to every page

**Reason**: The product owns its root layout, so there is nothing to add markup to.

**Migration**: Axonn's layout is its own (`take-the-studio-shell-into-axonn`).

### Requirement: `web-shell/FR-440` - a guide panel puts its actions in one row above an explained mute

**Reason**: The guide panel is drawn by the product.

**Migration**: Axonn's studio-shell spec carries it as studio FR-1095.

### Requirement: `web-shell/FR-441` — a failed revision is worded by the product first

**Reason**: The product words everything it draws, so there is no kit default to come second.

**Migration**: Axonn's studio-shell spec carries the wording as studio FR-1096.

### Requirement: `web-shell/FR-442` — a candidate's ending is drawn and folds into its lane

**Reason**: The transcript and its lanes are the product's to draw.

**Migration**: Axonn's `AxonnWeb.Shell.Transcript.Presenter` tests carry it.

### Requirement: `web-shell/FR-443` — the addressee tag is drawn only with a label

**Reason**: The composer is the product's to draw.

**Migration**: Axonn's `AxonnWeb.Shell.Composer` tests carry it.

## ADDED Requirements

### Requirement: `web-shell/FR-444` — the web kit draws and words nothing

No module under `packages/lagrange_web_kit/lib` SHALL render markup (a `~H`
sigil or a `.heex` template) or look up a user-facing string through
Gettext, except a file on the rule's allowlist, and each allowlist row
SHALL name the change that empties it or, for a screen every product
serves, say why the platform keeps it. The `source_rules` step SHALL report
each other match with its file and line.

#### Scenario: a component added to the kit fails the gate {#web-shell/FR-444/S1}

- **WHEN** a module under `packages/lagrange_web_kit/lib` renders `~H` and is not on the allowlist
- **THEN** the `source_rules` step fails naming that file and line

#### Scenario: a translated string added to the kit fails the gate {#web-shell/FR-444/S2}

- **WHEN** a module under `packages/lagrange_web_kit/lib` calls `gettext/1` or `dgettext/2` and is not on the allowlist
- **THEN** the `source_rules` step fails naming that file and line

#### Scenario: the kit is clean {#web-shell/FR-444/S3}

- **WHEN** the rule reads every file under `packages/lagrange_web_kit/lib`
- **THEN** it reports only files on the allowlist, and each row names its change or why the platform keeps it

### Requirement: `web-shell/FR-445` — the kit's utilities are named by their job, and the upgrade renames them

The kit's utilities SHALL be named by what they do, with no `Shell` segment
in a module name. `mix lagrange.upgrade` SHALL rewrite a product's
references to the old names, and running it twice SHALL change nothing the
second time.

#### Scenario: the upgrade renames a product's references {#web-shell/FR-445/S1}

- **GIVEN** a product whose router calls `LagrangeWeb.Shell.Router` and whose LiveView uses `LagrangeWeb.Shell.Live.RunFeed`
- **WHEN** the upgrade runs
- **THEN** they read `LagrangeWeb.Router` and `LagrangeWeb.RunFeed`, and the product compiles

#### Scenario: the upgrade is idempotent {#web-shell/FR-445/S2}

- **WHEN** the upgrade runs a second time over the same product
- **THEN** it changes no file
