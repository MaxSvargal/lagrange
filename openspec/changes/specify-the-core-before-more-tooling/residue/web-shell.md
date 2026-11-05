# Web shell behaviour with no requirement

Task 3.2 of `specify-the-core-before-more-tooling`, read on 2026-11-05 from
`lagrange_web_kit`'s public and extension modules (`@moduledoc tier:`). A
module is listed when its source cites no requirement the `web-shell` spec
or an open change's `web-shell` delta holds. The method is the one
`engine.md` states; the two columns on the right show ids of other
capabilities the module cites, and ids no spec holds.

Most of the listed shell modules cite `studio/FR-…` ids, which no spec
holds: the studio requirements were retired when the shell moved into the
framework, and the code kept their names.

## Groups, in the order to specify them

Each group lands as its own small change with residue only (design D3).

1. **What the web edge promises a client**: every response carries
   `nosniff` and the endpoint's policy, a socket accepts only its own
   origin, and the unauthenticated certificate endpoint never binds beyond
   loopback. `SecurityHeaders`, `Origin`, `InternalEndpoint`,
   `InternalEndpoint.Guard`. First because a gap here is a hole a stranger
   can use, and the rules are small and already tested. Opened as
   `specify-what-the-web-edge-promises`.
2. **Sign-in screens and the waiting tab**: the throttle, the reset form,
   the confirmation that admits a waiting tab without naming the address.
   `Auth.Throttle`, `Auth.ResetForm`, `IdentityAnnouncement`,
   `AuthOverrides`, `FrontDoorAuthOverrides`, `ConfirmationController`.
   Several cite `accounts/FR-…`; the residue is the throttle and the
   announcement, which may belong in `accounts`.
3. **The transcript and the composer**: what a person sees of a run and
   what their sentence does before the server answers.
   `Transcript.Presenter`, `Live.TranscriptPane`, `Composer`, `Chat`,
   `Draft`, `Live.Drafts`, `Live.FirstResponse`, `Interaction`.
   Deferred: waits for split-the-core (`split-the-core-from-the-agent-studio`),
   which moves these studio modules.
4. **The rail and the run feed**: `Rail`, `Rail.Presenter`,
   `Rail.Changes`, `Live.RailPane`, `Live.RunFeed`, `Live.Activity`.
   Deferred: waits for split-the-core (`split-the-core-from-the-agent-studio`),
   which moves these studio modules.
5. **Capability tiers and the budget gate**: `CapabilityTier`, `Tiers`,
   `Live.CapabilityTier`, `BudgetGate`, `Plan`, `Waiting`.
   Deferred: waits for split-the-core (`split-the-core-from-the-agent-studio`),
   which moves these studio modules.
6. **Errors a person sees**: `Live.ErrorPane`, `ErrorHTML`, `ErrorJSON`.
7. **Layout and settings**: `Layout`, `Header`, `SettingsCard`,
   `SettingsLayout`, `Settings.Members`, `Settings.Notifications`,
   `LandingArrangement`, `ProjectArrangement`, `ResizeHandle`,
   `WorkspaceViews`. Mostly markup; likely little residue.
8. **Words**: `Wording`, `Vocabulary`, `Guide`, `Suggestions`. Copy, not
   rules; likely an exemption rather than requirements.
   Deferred: waits for split-the-core (`split-the-core-from-the-agent-studio`),
   which moves these studio modules.
9. **Request plumbing**: `Plugs.BackgroundAnswer`, `Plugs.RawBody`,
   `Download`, `Serving`. `RawBody` serves `webhooks`; `Download` and
   `Serving` cite `assets` and `deployment`.

## Drift found on the way

- `LagrangeWeb.Plugs.Health` and `ExportController` cite `platform/FR-094`,
  which only the open change `port-the-products-to-the-standard-connection`
  holds. Its health scenario says the endpoint names the failing part;
  `Health` answers `unavailable: repo` and no more, which fits, but the
  test tagged `platform/FR-094/S1` will only link once that change
  archives.

## Modules

Read 182 modules; 86 public or extension; 76 cite none, 16063 lines.

### lagrange_web

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `LagrangeWeb.Interaction` | public | 859 | 12 | - | - |
| `LagrangeWeb.AuthOverrides` | public | 252 | 0 | - | - |
| `LagrangeWeb.IdentityAnnouncement` | public | 124 | 9 | - | - |
| `LagrangeWeb.FrontDoorAuthOverrides` | public | 58 | 0 | - | - |
| `LagrangeWeb.InternalEndpoint` | public | 53 | 2 | - | - |
| `LagrangeWeb.TenantSession` | public | 44 | 2 | accounts/FR-060 | - |
| `LagrangeWeb.Validator` | public | 24 | 1 | assets/FR-010 | - |

### lagrange_web/auth

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `LagrangeWeb.Auth.IdentityForm` | public | 321 | 4 | accounts/FR-025, accounts/FR-028 | - |
| `LagrangeWeb.Auth.Throttle` | public | 284 | 14 | - | - |
| `LagrangeWeb.Auth.ResetForm` | public | 173 | 7 | - | - |

### lagrange_web/controllers

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `LagrangeWeb.AuthController` | public | 425 | 14 | accounts/FR-010, accounts/FR-017, accounts/FR-019, accounts/FR-025, accounts/FR-034 | - |
| `LagrangeWeb.OrganizationController` | extension | 231 | 4 | accounts/FR-016, accounts/FR-060 | - |
| `LagrangeWeb.OrganizationHTML` | public | 214 | 16 | - | - |
| `LagrangeWeb.AssetController` | public | 194 | 6 | assets/FR-005, assets/FR-008, assets/FR-010, assets/FR-018, assets/FR-022 | assets/FR-020 |
| `LagrangeWeb.InvitationController` | public | 97 | 2 | accounts/FR-023 | - |
| `LagrangeWeb.ExportController` | public | 46 | 1 | platform/FR-094, tenancy/FR-031 | - |
| `LagrangeWeb.ConfirmationController` | extension | 30 | 1 | - | - |
| `LagrangeWeb.ErrorHTML` | public | 25 | 1 | - | - |
| `LagrangeWeb.ErrorJSON` | public | 22 | 1 | - | - |

### lagrange_web/interaction

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `LagrangeWeb.Interaction.Telemetry` | public | 157 | 7 | - | - |

### lagrange_web/internal_endpoint

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `LagrangeWeb.InternalEndpoint.Guard` | extension | 48 | 4 | - | - |

### lagrange_web/live

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `LagrangeWeb.Live.PasskeysLive` | public | 248 | 11 | accounts/FR-029 | - |

### lagrange_web/plugs

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `LagrangeWeb.Plugs.BackgroundAnswer` | public | 88 | 5 | - | - |
| `LagrangeWeb.Plugs.Health` | public | 47 | 3 | platform/FR-094 | - |
| `LagrangeWeb.Plugs.RawBody` | public | 31 | 5 | - | - |

### lagrange_web/shell

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `LagrangeWeb.Shell.Rail` | public | 1059 | 5 | - | studio/FR-038, studio/FR-1007 |
| `LagrangeWeb.Shell.Composer` | public | 898 | 1 | - | studio/FR-039, studio/FR-204, studio/FR-210, studio/FR-215 |
| `LagrangeWeb.Shell.Wording` | public | 877 | 27 | - | studio/FR-057 |
| `LagrangeWeb.Shell.State` | public | 583 | 11 | - | studio/FR-162 |
| `LagrangeWeb.Shell.Plan` | public | 496 | 8 | - | agents/FR-332 |
| `LagrangeWeb.Shell.SettingsCard` | public | 396 | 19 | - | - |
| `LagrangeWeb.Shell.Layout` | extension | 303 | 1 | - | - |
| `LagrangeWeb.Shell.CapabilityTier` | public | 285 | 11 | platform/FR-094 | - |
| `LagrangeWeb.Shell.CoreComponents` | public | 284 | 7 | - | studio/FR-162, studio/FR-264 |
| `LagrangeWeb.Shell.Chat` | extension | 269 | 2 | - | agents/FR-431, studio/FR-237 |
| `LagrangeWeb.Shell.Tiers` | public | 216 | 5 | - | studio/FR-036 |
| `LagrangeWeb.Shell.SettingsLayout` | public | 194 | 21 | - | - |
| `LagrangeWeb.Shell.WorkspaceViews` | extension | 149 | 1 | - | - |
| `LagrangeWeb.Shell.Waiting` | public | 143 | 2 | - | studio/FR-071 |
| `LagrangeWeb.Shell.Suggestions` | public | 131 | 6 | - | - |
| `LagrangeWeb.Shell.BudgetGate` | public | 128 | 2 | - | agents/FR-426 |
| `LagrangeWeb.Shell.Header` | public | 122 | 1 | - | - |
| `LagrangeWeb.Shell.LandingArrangement` | extension | 120 | 1 | - | studio/FR-215, studio/FR-550 |
| `LagrangeWeb.Shell.UI` | extension | 109 | 1 | - | - |
| `LagrangeWeb.Shell.Declarations` | public | 86 | 5 | - | - |
| `LagrangeWeb.Shell.Type` | public | 74 | 1 | - | - |
| `LagrangeWeb.Shell.Canvas` | public | 72 | 1 | - | - |
| `LagrangeWeb.Shell.Hooks` | public | 70 | 3 | platform/FR-062 | - |
| `LagrangeWeb.Shell.Guide` | public | 65 | 3 | - | - |
| `LagrangeWeb.Shell.ResizeHandle` | public | 65 | 1 | - | - |
| `LagrangeWeb.Shell.Vocabulary` | public | 43 | 4 | - | - |
| `LagrangeWeb.Shell.Draft` | public | 40 | 10 | - | - |
| `LagrangeWeb.Shell.Redraw` | public | 33 | 3 | testing/FR-045 | - |
| `LagrangeWeb.Shell.ProjectArrangement` | extension | 32 | 1 | - | - |

### lagrange_web/shell/canvas

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `LagrangeWeb.Shell.Canvas.Presenter` | public | 237 | 21 | - | - |
| `LagrangeWeb.Shell.Canvas.AgentCursors` | public | 83 | 1 | - | - |

### lagrange_web/shell/live

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `LagrangeWeb.Shell.Live.TranscriptPane` | public | 1207 | 20 | - | agents/FR-431, studio/FR-218 |
| `LagrangeWeb.Shell.Live.RunFeed` | extension | 171 | 6 | platform/FR-020 | - |
| `LagrangeWeb.Shell.Live.CapabilityTier` | public | 155 | 2 | - | - |
| `LagrangeWeb.Shell.Live.ErrorPane` | public | 153 | 8 | - | - |
| `LagrangeWeb.Shell.Live.Activity` | public | 87 | 4 | - | studio/FR-043 |
| `LagrangeWeb.Shell.Live.ClientScope` | public | 58 | 6 | - | - |
| `LagrangeWeb.Shell.Live.Routes` | public | 34 | 7 | - | - |
| `LagrangeWeb.Shell.Live.FirstResponse` | public | 31 | 2 | - | - |
| `LagrangeWeb.Shell.Live.RailPane` | public | 12 | 1 | - | - |
| `LagrangeWeb.Shell.Live.Drafts` | public | 10 | 2 | - | - |

### lagrange_web/shell/live/transcript_pane

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `LagrangeWeb.Shell.Live.TranscriptPane.Host` | extension | 44 | 1 | - | - |

### lagrange_web/shell/rail

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `LagrangeWeb.Shell.Rail.Presenter` | public | 79 | 9 | - | - |
| `LagrangeWeb.Shell.Rail.Changes` | public | 47 | 3 | - | - |

### lagrange_web/shell/settings

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `LagrangeWeb.Shell.Settings.Members` | public | 207 | 9 | accounts/FR-047 | - |
| `LagrangeWeb.Shell.Settings.Notifications` | public | 97 | 1 | accounts/FR-048 | - |

### lagrange_web/shell/transcript

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `LagrangeWeb.Shell.Transcript.Presenter` | extension | 1655 | 48 | - | - |

### lagrange_web_kit

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `LagrangeWebKit.Download` | public | 126 | 3 | assets/FR-018, assets/FR-019, assets/FR-023 | - |
| `LagrangeWebKit.Origin` | public | 75 | 5 | - | - |
| `LagrangeWebKit.Serving` | public | 30 | 3 | deployment/FR-070, deployment/FR-121 | - |
| `LagrangeWebKit.SecurityHeaders` | public | 28 | 2 | - | - |
