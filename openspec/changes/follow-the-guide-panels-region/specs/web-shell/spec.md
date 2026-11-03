## ADDED Requirements

### Requirement: `web-shell/FR-412` — a guide panel follows its region

A guide panel SHALL lie where its region is now. When an ancestor of the region moves it by a transition or an animation, without resizing it, the panel SHALL follow it on each frame of the motion and SHALL rest inside the region once the motion ends. Whether the panel is a sheet SHALL be decided from layout widths, so the motion does not switch it.

#### Scenario: an ancestor slides without resizing {#web-shell/FR-412/S1}
- **WHEN** a guide panel is open over a region narrower than the panel, and the region's column slides on a `translate` transition
- **THEN** once the motion ends the panel's rect lies inside the region's rect
- **AND** the panel is a sheet on every frame of the slide
