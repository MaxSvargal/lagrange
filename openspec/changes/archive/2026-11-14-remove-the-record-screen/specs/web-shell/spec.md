## REMOVED Requirements

### Requirement: `web-shell/FR-429` — a screen is an AshBackpex resource page over the product base, and a wrong one does not compile

**Reason**: `LagrangeWeb.Screen` has no product user, and the owner
decided on 2026-11-11 that record pages belong to the products, not the
platform.

**Migration**: None. No product calls `use LagrangeWeb.Screen`. A product
that wants a declared record page uses `AshBackpex.LiveResource` itself.

### Requirement: `web-shell/FR-425` — columns and fields are drawn by attribute type

**Reason**: It describes how a screen draws its fields; the screen is
deleted.

**Migration**: None; see `web-shell/FR-429`.

### Requirement: `web-shell/FR-426` — an action is shown by policy

**Reason**: It describes a screen's item actions; the screen is deleted.

**Migration**: None; see `web-shell/FR-429`.

### Requirement: `web-shell/FR-427` — one router call mounts every screen and its menu entry

**Reason**: `lagrange_screens/1` and `SideNav.screen_nav/1` mount and list
screens only; both are deleted with the screen.

**Migration**: None; see `web-shell/FR-429`.

### Requirement: `web-shell/FR-428` — a screen leaves the template in two steps and keeps its entry

**Reason**: It describes a screen's own field modules and LiveView; the
screen is deleted.

**Migration**: None; see `web-shell/FR-429`.
