# web-shell Specification

## Purpose
The screens and components the shell draws for every product, and the rules that keep shell source free of any product.

## Requirements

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
