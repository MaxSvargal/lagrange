## Why

`lagrange_web_kit` still draws three product pages: the organization picker
(`/organizations`), the invitation page (`/invitations/:id`) and the export
link's page (`/exports/:token`), mounted by `lagrange_routes/1`. Their text
lives in the kit's catalogue, which carries English and Russian only
(`packages/lagrange_web_kit/priv/gettext/ru/LC_MESSAGES/default.po:11`), so a
product in any other language shows these pages half-translated (VetinOS
BUG-232 in Axonn). `keep-only-shared-utilities-in-the-web-kit` left them on
the `web-shell/FR-444` allowlist as a follow-up. Axonn now serves its own
copies, localized in its eight languages, and mounts
`lagrange_routes(except: [:organizations, :invitations])`.

## What Changes

- **BREAKING** `LagrangeWeb.OrganizationController`, `OrganizationHTML`,
  `InvitationController`, `InvitationHTML`, `ExportController` and
  `ExportHTML`, with their templates, are deleted, and so are the
  `:organizations` and `:invitations` route groups of `lagrange_routes/1`.
  `except:` takes `:auth` only.
- **`LagrangeWeb.SessionBinding`** gives a product's pages what the
  deleted controllers shared: `enter/3` (bind, telemetry, session write,
  where to go next), `refusal_status/1`, `creation_status/1` and
  `creation_form/1`.
- **`Lagrange.Accounts.Invitation.state/1`** answers where an invitation
  stands (pending, expired, superseded, accepted).
- `LagrangeWeb.Plugs.BindOrganization` words its own refusal flash, which
  it took from `OrganizationHTML`.
- The binding tests run through a test product's picker built on
  `SessionBinding`.
- Amends `settle-the-identity-surfaces` (drops the picker from
  `web-shell/FR-435` and its `S2`) and `headless-platform-routes`
  (`web-shell/FR-411/S2` leaves out `:auth`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-shell`: `FR-410` mounts no product page; adds `FR-446`, the
  session-binding helper.

## Impact

- `packages/lagrange_web_kit`: controllers, HTML modules, templates and
  route groups deleted; `SessionBinding` added; README, CHANGELOG,
  `api.snapshot`, golden route table.
- `packages/lagrange_kernel`: `Invitation.state/1`; usage rules name the
  product's pages.
- `ops`: the FR-444 allowlist drops eight rows and gains the plug's flash.

## Non-Goals

- The generator's own organization and invitation templates, which a
  generated app already owns.
- The sign-in, reset and confirmation screens.

## Consumers

- Axonn.
  Cost: drops `except:` after the pin bump; its copies call `SessionBinding`.
  Escape hatch: none needed; it already serves its own pages.
- Reelsberry.
  Cost: takes its own picker, invitation and export pages, in English and
  Russian, before the pin bump.
  Escape hatch: copy the deleted modules from Lagrange at an earlier commit.
