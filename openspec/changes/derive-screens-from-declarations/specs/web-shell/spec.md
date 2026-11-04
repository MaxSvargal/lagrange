## ADDED Requirements

### Requirement: `web-shell/FR-412` — a screen is declared over one resource, and a wrong declaration does not compile

A web module SHALL declare a screen over one Ash resource with a `key`, a
`title` (plural and singular), an `area`, a `path`, a `list`, a `card` and
`actions`. Compilation SHALL fail, naming the screen and the entry, when a
listed field is not a public attribute, calculation or aggregate of the
resource, when an action is not defined on it, when two screens share a
`key`, and when two paths overlap.

#### Scenario: a misspelt column does not compile {#web-shell/FR-412/S1}
- **WHEN** a screen over a resource with `name` lists the column `nmae`
- **THEN** compilation fails naming the screen and `nmae`

#### Scenario: two screens on one path do not compile {#web-shell/FR-412/S2}
- **WHEN** two screens declare the path `/catalog/items`
- **THEN** compilation fails naming both screens

### Requirement: `web-shell/FR-413` — columns and fields are drawn by attribute type

A list column and a card field SHALL be drawn from the attribute's type
through `LagrangeWeb.Format`: money and quantities as decimals in the
reader's locale, dates as dates, a reference as the referenced record's
title linking to its screen. A card field SHALL be required when its
attribute has `allow_nil?: false`, and a reference field SHALL be chosen
through a picker that lists only rows the actor may read. A field the
actor may not read SHALL not be drawn.

#### Scenario: a reference column links to its screen {#web-shell/FR-413/S1}
- **GIVEN** a screen for items whose column `unit_id` references a resource that has its own screen
- **WHEN** the list is drawn
- **THEN** the column shows the unit's title as a link to the unit's card

#### Scenario: the picker shows only readable rows {#web-shell/FR-413/S2}
- **GIVEN** a reference field whose resource's read policy hides some rows from the actor
- **WHEN** the actor opens the picker
- **THEN** the hidden rows are not offered

### Requirement: `web-shell/FR-414` — an action is shown by policy and answers at its tier

A declared action SHALL be drawn as a control carrying `data-action` with
the action's name, only when `Ash.can?` answers true for the actor and the
record. Running it SHALL call that Ash action and nothing else. Each
declared action SHALL be recorded at one responsiveness tier of
`LagrangeWeb.Interaction`; an action with `confirm` SHALL ask before it
runs and be recorded at `:confirmed`.

#### Scenario: a refused action is not drawn {#web-shell/FR-414/S1}
- **GIVEN** a screen declaring `archive`, and an actor whose policy refuses `archive`
- **WHEN** the card is drawn for that actor
- **THEN** no control with `data-action="archive"` is on the page

### Requirement: `web-shell/FR-415` — one router call mounts every screen and its menu entry

One router call SHALL mount the routes of every declared screen, and the
shell's navigation SHALL list each screen under its `area` with its
`title`, from the declarations alone.

#### Scenario: a new screen appears without a router edit {#web-shell/FR-415/S1}
- **WHEN** a product adds a screen declaration and changes nothing else
- **THEN** its path answers and its title is in the navigation under its area

### Requirement: `web-shell/FR-416` — a screen leaves the template in three steps and keeps its entry

A screen SHALL be able to replace a field's drawing with its own
component, add a block to the card that receives the record and the
actor's permissions, or name its own LiveView for the whole screen. A
screen with its own LiveView SHALL keep its route, its navigation entry
and its derived surface suite.

#### Scenario: an own LiveView keeps its menu entry {#web-shell/FR-416/S1}
- **WHEN** a screen declares its own LiveView
- **THEN** its path draws that LiveView and its title is still in the navigation
