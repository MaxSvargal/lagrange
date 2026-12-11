## ADDED Requirements

### Requirement: `web-shell/FR-1955` - a live link and back or forward paint at once

Under an element marked `data-optimistic-shell`, `live_optimistic` SHALL mark a pressed live link (`data-phx-link`) `aria-busy="true"` in the frame of the press, until the navigation ends. When the target location has a snapshot (`web-shell/FR-1956`), it SHALL paint that snapshot in the same frame, inert, in place of the live main view, and remove it when the live view has replaced the main view or the page-loading event ends; back and forward SHALL do the same for the location they land on. A press on a control SHALL keep its drawing at once and settling on the reply. Each paint SHALL record a `live_optimistic:paint` performance mark.

#### Scenario: a visited location paints before the server answers {#web-shell/FR-1955/S1}
- **GIVEN** a shell whose location `/b` was visited, and a server that answers navigation after 300 ms
- **WHEN** the person presses a live link to `/b`
- **THEN** the snapshot of `/b` is in the document and inert in the next frame, the live main view is hidden, and when the live view of `/b` arrives the snapshot is gone and the main view shown

#### Scenario: an unvisited location marks the link {#web-shell/FR-1955/S2}
- **GIVEN** a shell with no snapshot of `/c`
- **WHEN** the person presses a live link to `/c`
- **THEN** the link carries `aria-busy="true"` in the next frame, no snapshot is painted, and the mark is gone when the navigation ends

#### Scenario: back paints the previous location {#web-shell/FR-1955/S3}
- **GIVEN** a shell where the person moved from visited `/a` to `/b`
- **WHEN** the person goes back
- **THEN** the snapshot of `/a` is painted before the live view of `/a` arrives

### Requirement: `web-shell/FR-1956` - visited locations are cached per scope and build

`live_optimistic` SHALL keep, for each location rendered inside a shell, a snapshot of its main view in IndexedDB under the SHA-256 digest of the shell's `data-optimistic-scope`, the shell's `data-optimistic-build` and the location's path and query, with the record keys its `data-optimistic-record` elements name. It SHALL refresh a location's snapshot after the live view changes it, keep at most 50 locations per scope by last visit, and read a snapshot without waiting on storage. With `data-optimistic-prefetch` on the shell, hovering or focusing a live link to a location without a snapshot SHALL fetch that location's page once per page view and keep its main view as the snapshot.

#### Scenario: one location's snapshot is read back under its key {#web-shell/FR-1956/S1}
- **GIVEN** a snapshot of `/b` stored under scope `u1:t1` and build `v1`
- **WHEN** the snapshots are opened for the same scope and build
- **THEN** the snapshot of `/b` is returned with its records

#### Scenario: the least recently visited location leaves past the limit {#web-shell/FR-1956/S2}
- **GIVEN** 50 locations stored
- **WHEN** a 51st is stored
- **THEN** the location visited least recently is gone and the other 50 remain

#### Scenario: a hovered link is fetched once {#web-shell/FR-1956/S3}
- **GIVEN** a shell with `data-optimistic-prefetch` and no snapshot of `/c`
- **WHEN** the person hovers the live link to `/c` twice
- **THEN** `/c` is fetched once and its snapshot is stored

### Requirement: `web-shell/FR-1957` - the server invalidates snapshots by record

A live view SHALL be able to push the event `live_optimistic:invalidate` with `records`, a list of the record keys a change touched; `live_optimistic` SHALL drop every snapshot naming one of them, and every snapshot when the event carries `all: true`. A shell whose `data-optimistic-build` differs from the stored build SHALL drop every snapshot before reading one.

#### Scenario: a changed record drops the snapshots naming it {#web-shell/FR-1957/S1}
- **GIVEN** snapshots of `/rows` naming `tenant:t1:row:7` and of `/other` naming `tenant:t1:row:8`
- **WHEN** the live view pushes `live_optimistic:invalidate` with records `["tenant:t1:row:7"]`
- **THEN** the snapshot of `/rows` is gone and that of `/other` remains

#### Scenario: a new build drops every snapshot {#web-shell/FR-1957/S2}
- **GIVEN** snapshots stored under build `v1`
- **WHEN** a shell with build `v2` opens the snapshots
- **THEN** none of them is returned

### Requirement: `web-shell/FR-1958` - offline, visited locations open read-only

`LiveOptimistic.ServiceWorker` SHALL serve the package's service worker at `/live_optimistic_sw.js` with `Service-Worker-Allowed: /` and no caching, and pass every other request on. The service worker SHALL keep same-origin scripts, styles, fonts and manifests the page lists, answer them from that cache and refresh them, and answer a navigation the network cannot answer with the app shell the page stored: its document with the shell element emptied. Opened that way, `live_optimistic` SHALL paint the location's snapshot inert inside the shell and show every element marked `data-optimistic-offline-badge`, or show every element marked `data-optimistic-unsaved` when the location has no snapshot, and reload when the browser comes back online. A connected page that goes offline SHALL show the badge until it is online again.

#### Scenario: a visited location opens offline {#web-shell/FR-1958/S1}
- **GIVEN** a page that stored its shell and a snapshot of `/b`, and a server that no longer answers
- **WHEN** the person opens `/b`
- **THEN** the snapshot of `/b` is shown inert with the offline badge, and no control in it sends anything

#### Scenario: an unvisited location says it was not saved {#web-shell/FR-1958/S2}
- **GIVEN** the page of S1
- **WHEN** the person opens `/never`
- **THEN** the shell is empty and the unsaved notice is shown

#### Scenario: the worker is served once and other paths pass {#web-shell/FR-1958/S3}
- **WHEN** a request for `/live_optimistic_sw.js` and one for `/other` pass the plug
- **THEN** the first is answered with the worker's JavaScript, `Service-Worker-Allowed: /` and `Cache-Control: no-cache`, and the second goes on unchanged

### Requirement: `web-shell/FR-1959` - an offline press is queued and replayed in order

Under a shell, a press made while the live socket is disconnected SHALL be drawn as pending with `data-optimistic-queued`, put in an outbox with an `optimistic_key` unique to it in its payload, and sent in press order when the view reconnects, each after the previous one's reply. An accepted reply SHALL settle it; a refusal, a failure or a press whose element left SHALL restore the drawing, run its `:refused` command, and show the reply's `reason` in the first element marked `data-optimistic-refusal`. A control with `offline: "decline"`, or a page without a shell, SHALL decline the press as before. While the outbox holds a press, leaving the page SHALL ask the browser to confirm. The client SHALL apply no queued press as a settled value before its reply.

#### Scenario: queued presses replay in order {#web-shell/FR-1959/S1}
- **GIVEN** an outbox holding presses A then B
- **WHEN** the view reconnects
- **THEN** A is sent, B is sent only after A's reply, and each carries its own `optimistic_key`

#### Scenario: a refused replay restores and tells why {#web-shell/FR-1959/S2}
- **GIVEN** an outbox holding press A
- **WHEN** the view reconnects and the server answers `%{ok: false, reason: "No right to change fields"}`
- **THEN** A's drawing is restored and the refusal element shows "No right to change fields"

#### Scenario: a declining control keeps today's behaviour {#web-shell/FR-1959/S3}
- **GIVEN** a shell and a control with `offline: "decline"`
- **WHEN** it is pressed while disconnected
- **THEN** nothing is queued or sent, the drawing does not change, and the notice is shown

### Requirement: `web-shell/FR-1960` - the cache holds the least data and one scope

`live_optimistic` SHALL store snapshots, the app shell and the cached assets of one scope at a time: a shell whose scope digest or build differs from the stored one, a shell with an empty scope, and a press on an element marked `data-optimistic-forget` SHALL delete them all before anything else is stored. A snapshot and the stored shell SHALL hold no content of an element marked `data-optimistic-sensitive`, no password value, no CSRF token, no script, no `id` and no `phx-` or `data-phx-` attribute.

#### Scenario: another tenant reads nothing of the first {#web-shell/FR-1960/S1}
- **GIVEN** snapshots stored under scope `u1:t1`
- **WHEN** a shell with scope `u1:t2` opens the snapshots
- **THEN** none of `u1:t1`'s snapshots is returned and none remains stored

#### Scenario: sign-out wipes the cache {#web-shell/FR-1960/S2}
- **GIVEN** stored snapshots and a sign-out link marked `data-optimistic-forget`
- **WHEN** the person presses it
- **THEN** no snapshot, stored shell or cached asset remains

#### Scenario: a sensitive field never reaches storage {#web-shell/FR-1960/S3}
- **GIVEN** a location showing an element marked `data-optimistic-sensitive` with text `IBAN DE00`, a password input with a value, and a CSRF token input
- **WHEN** its snapshot is stored
- **THEN** the stored snapshot contains none of them
