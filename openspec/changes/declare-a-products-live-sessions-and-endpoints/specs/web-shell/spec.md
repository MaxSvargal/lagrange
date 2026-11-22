## ADDED Requirements

### Requirement: `web-shell/FR-448` — a live session names its scope and gets the shell's chain

`LagrangeWeb.Router` SHALL provide `lagrange_live_session/3`. It SHALL expand to a Phoenix `live_session` whose session generator and `on_mount` hooks match the scope it names: `:public`, `:account` or `:tenant`. The hooks SHALL be in the order `LagrangeWeb.Hooks` documents, and the product's own hooks SHALL follow them. Other `live_session` options SHALL pass through. An unknown scope SHALL fail compilation with the three scope names.

#### Scenario: a tenant session {#web-shell/FR-448/S1}
- **GIVEN** a router with `lagrange_live_session :studio, scope: :tenant, on_mount: [MyHook]`
- **WHEN** the router compiles
- **THEN** the session's hooks are `:sandbox`, `set_otp_app`, `:member`, `:tenant`, `:locale` and `MyHook` in that order, and its session generator carries `LagrangeWeb.Hooks.session/1`

#### Scenario: an account session has no tenant stage {#web-shell/FR-448/S2}
- **GIVEN** a router with `lagrange_live_session :account, scope: :account`
- **WHEN** the router compiles
- **THEN** the session's hooks hold no `:tenant` stage, and its session generator carries no `LagrangeWeb.Hooks.session/1`

#### Scenario: an unknown scope {#web-shell/FR-448/S3}
- **GIVEN** a router with `lagrange_live_session :x, scope: :org`
- **WHEN** it compiles
- **THEN** compilation fails naming `:public`, `:account` and `:tenant`
