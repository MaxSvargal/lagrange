## ADDED Requirements

### Requirement: `coding-loop/FR-573` - an item open past its age is sent to a person

At each tick the watch SHALL send every open inbox item addressed to the
orchestrator or a person that is older than `health: [escalate_minutes:]`
(default 60; 0 for a stall, an idle seat or a parked failure) through
`on_wait` and through the command `LAGRANGE_REACT_ALERT` names when set,
with the item's text and its recommended answer, and SHALL put it first in
the next brief. While the item stays open it SHALL be sent again every
`health: [escalate_repeat_hours:]` hours (default 4). A send SHALL be an
event keyed by item and send number, so a restarted watch sends no
duplicate. When neither channel is set, the watch SHALL record
`alert_unrouted` once per item, and `status` SHALL print a `warning:` line
naming it.

#### Scenario: an ask past its age is sent once {#coding-loop/FR-573/S1}
- **GIVEN** an orchestrator ask opened 61 minutes ago, `on_wait` set to a command that records its input, and `escalate_minutes` 60
- **WHEN** the watch ticks twice
- **THEN** the command ran once with the ask's text and recommended answer, and the brief lists the ask first

#### Scenario: a host with no channel says so {#coding-loop/FR-573/S2}
- **GIVEN** a stall item opened now, `on_wait` unset and `LAGRANGE_REACT_ALERT` unset
- **WHEN** the watch ticks and `mix lagrange.loop status` runs
- **THEN** one `alert_unrouted` event names the item and `status` prints a `warning:` line naming it

### Requirement: `coding-loop/FR-574` - the age of open items is a figure

`mix lagrange.loop metrics` SHALL show per day the age p50 and maximum of
the open orchestrator and person items and the count older than
`escalate_minutes`, and `status` and the brief SHALL show the oldest open
item's age in minutes.

#### Scenario: the oldest item's age is shown {#coding-loop/FR-574/S1}
- **GIVEN** open items aged 5, 30 and 200 minutes and `escalate_minutes` 60
- **WHEN** `mix lagrange.loop metrics` and `mix lagrange.loop status` run
- **THEN** `metrics` shows p50 30, max 200 and 1 over the threshold, and `status` shows `oldest item 200 min`
