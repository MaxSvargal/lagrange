## MODIFIED Requirements

### Requirement: `coding-loop/FR-238` - status shows a red main when the mirror records one

The base verdict SHALL be the newest finished `green-full` row of the
host's verdict stream (`deployment/FR-359`) for the repository and a
commit on the base. When the stream holds no such row, it SHALL be the
marker as before: the file `lagrange-green-failed` in the repository's
`origin` when that is an existing local directory. `mix lagrange.loop
status` SHALL, when the base verdict is red, show a line `Red main:
<sha> <log path or reason>` before the runs, from the row's commit and
log or class, else from the marker's text, and `status --json` SHALL
carry the same text as `red_main`. It SHALL show nothing when the
verdict is green, or when there is no row, no marker file or no local
`origin`.

#### Scenario: a marker in the mirror shows the sha and the log path {#coding-loop/FR-238/S1}
- **GIVEN** a checkout whose `origin` is a directory holding `lagrange-green-failed` with a sha and a log path, and a stream with no `green-full` row for it
- **WHEN** `status` is reported
- **THEN** the report and the JSON carry the sha and the log path on a `Red main:` line

#### Scenario: no marker shows nothing {#coding-loop/FR-238/S2}
- **GIVEN** a checkout whose `origin` is a directory without the file, and another with no origin, and a stream with no row for either
- **WHEN** `status` is reported
- **THEN** neither report has a `Red main:` line

#### Scenario: the stream's verdict wins over the marker {#coding-loop/FR-238/S3}
- **GIVEN** a checkout whose `origin` is a URL, and a stream whose newest `green-full` row for a commit on the base is red at `def456` with log `/srv/y.log`
- **WHEN** `status` is reported, and again after a green `green-full` row for a later commit on the base, with a stale marker in a local mirror
- **THEN** the first report has `Red main: def456 /srv/y.log`, and the second has no `Red main:` line

### Requirement: `coding-loop/FR-274` - a base red past a threshold opens an item

On the first tick that reads the base verdict of `coding-loop/FR-238`
as red after a green one or none, the watch SHALL record a `base_red`
event with the verdict's sha and reason. On the first tick that reads
it as green, or reads no marker and no row, after a `base_red`, it
SHALL record a `base_green` event. While the base has been red for
`loop: [health: [red_minutes:]]` or longer (default 120), counted from
that `base_red`, the watch SHALL keep one open item addressed to the
orchestrator. The item SHALL name the sha, the time the base turned
red, the verdict's reason, and how many commits `green` is behind the
base when `green` exists. The watch SHALL run `on_wait` once when it
opens the item, and SHALL close the item on `base_green`. A marker
or a red row whose sha `origin/green` is at or past SHALL read as
green, so the `base_green` it records carries the reason `green is at
SHA` and the item closes with it. With `red_minutes: nil` it SHALL open no item; the events stay.

#### Scenario: red under the threshold opens nothing {#coding-loop/FR-274/S1}
- **GIVEN** a red `green-full` row for `abc123` with log `/srv/x.log` first read 60 minutes ago, and `red_minutes: 120`
- **WHEN** the watch ticks
- **THEN** one `base_red` event exists and no red base item is open

#### Scenario: red past the threshold opens one item {#coding-loop/FR-274/S2}
- **GIVEN** the same verdict first read 121 minutes ago
- **WHEN** the watch ticks twice
- **THEN** one item names `abc123`, the time the base turned red and `/srv/x.log`, and `on_wait` ran once

#### Scenario: green closes it {#coding-loop/FR-274/S3}
- **GIVEN** an open red base item
- **WHEN** a green `green-full` row for a later commit on the base is appended, and the watch ticks
- **THEN** a `base_green` event is recorded and the item is closed

#### Scenario: green past the red sha closes a stale item {#coding-loop/FR-274/S4}
- **GIVEN** an open red base item for `abc123`, a marker that still names `abc123` and no stream row, and `origin/green` moved to a descendant of `abc123`
- **WHEN** the watch ticks
- **THEN** a `base_green` event with `green is at <sha>` is recorded, the item is closed, and the next tick opens no item

## ADDED Requirements

### Requirement: `coding-loop/FR-747` - a base verdict the watch cannot read is named

When the watch can read neither a `green-full` row for the base nor the
marker, because the stream is missing or unreadable, `origin` is not a
local directory, or the mirror cannot be read, it SHALL record one
`base_unknown` event with the reason when the reason changes, and
`status` SHALL show `base verdict unknown: REASON` before the runs. A
tick that reads a verdict again SHALL drop the line. A `base_unknown`
SHALL neither open nor close a red base item.

#### Scenario: no stream and an origin that is a URL {#coding-loop/FR-747/S1}
- **GIVEN** a host with no verdict stream file and a checkout whose `origin` is `ssh://host/repo.git`
- **WHEN** the watch ticks twice and `status` is reported
- **THEN** one `base_unknown` event names both causes and `status` shows `base verdict unknown:` with them

#### Scenario: a verdict read again drops the line {#coding-loop/FR-747/S2}
- **GIVEN** a `base_unknown` state and then a green `green-full` row for the base
- **WHEN** the watch ticks and `status` is reported
- **THEN** no `base verdict unknown` line is shown and no red item is opened or closed
