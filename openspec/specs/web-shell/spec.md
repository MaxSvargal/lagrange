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

### Requirement: `web-shell/FR-424` - a signed-in person changes their password in place

The web kit SHALL offer a signed-in person a page that changes their password with the current and a new password, keeping the person's current session and ending their other sessions. When the product's authority answers `:change_password` for an organization, the refusal SHALL send the person to that page, and after the new password is set the binding SHALL complete without a new sign-in. The page SHALL link the reset flow for a forgotten password.

#### Scenario: the authority asks for a new password {#web-shell/FR-424/S1}
- **GIVEN** an authority that answers `:change_password` for member M of organization O
- **WHEN** M opens a page of O
- **THEN** M is sent to the password page, and after setting a password the rules accept, lands on the page of O asked for, bound to O

#### Scenario: a password the rules refuse {#web-shell/FR-424/S2}
- **GIVEN** the password page and organization rules that refuse the new password
- **WHEN** M submits it
- **THEN** the page shows the rule's message, the password is unchanged, and M stays signed in
