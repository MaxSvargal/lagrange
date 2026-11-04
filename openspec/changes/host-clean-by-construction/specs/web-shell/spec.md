## ADDED Requirements

### Requirement: `web-shell/FR-412` — a catch-up read hands its events to the host

When the shell starts following a run, the events its catch-up read finds past the history it was given SHALL reach the hosting view's `handle_feed/2`, exactly as live deliveries do, so a host learns the run moved without reading the run again. An event that reached `handle_feed/2` once SHALL NOT reach it a second time.

#### Scenario: the run moves during the transcript read {#web-shell/FR-412/S1}
- **GIVEN** a transcript read of a conversation whose latest run is at `seq` 7
- **WHEN** the run writes events 8 and 9, ending its role, before the read lands
- **THEN** the host's `handle_feed/2` receives events 8 and 9 once, and the composer no longer addresses the finished role

#### Scenario: the live copies of the caught-up events {#web-shell/FR-412/S2}
- **GIVEN** events 8 and 9 handed to the host by the catch-up read
- **WHEN** their live broadcasts arrive
- **THEN** `handle_feed/2` is not called with them again

#### Scenario: nothing moved {#web-shell/FR-412/S3}
- **WHEN** the run wrote nothing between the read and the subscription
- **THEN** `handle_feed/2` is not called for the catch-up
