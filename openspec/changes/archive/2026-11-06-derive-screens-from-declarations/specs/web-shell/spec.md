## ADDED Requirements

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
