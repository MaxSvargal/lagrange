## Why

`Lagrange.Hosting.Probe` asks a sandbox's routes over HTTP through two redirect loops written side by side:

- `hop/4` and `redirected/5` (`packages/lagrange_hosting/lib/lagrange/hosting/probe.ex:170-205`) for `serves/3`, bounded by the route deadline and answering `{:ok, :looped}`;
- `fetch/3` (`packages/lagrange_hosting/lib/lagrange/hosting/probe.ex:254-283`) for `links_served/2`, with no deadline, answering a loop as an error string.

They have drifted, and a person's generation or publish pays for it:

- `links_served/2` reports a route that redirects to itself as `"/ never answered: \"/ redirected more than 10 times\""` (`packages/lagrange_hosting/lib/lagrange/hosting/probe.ex:217`), where `serves/3` says `"/ redirected more than 10 times"` (`:141`).
- Both read every body whole, though `serves/3` asks only for a status. A route that answers `200` and keeps streaming (a server-sent event feed, a long poll) holds the gate past its deadline, because `Lagrange.Poll.until/2` runs the request inline (`:152`) and `Task.async_stream/3` waits with `timeout: :infinity` (`:112`). The person's generation or publish then waits forever.

## What Changes

- One request loop in `Probe` follows same-address redirects up to `@max_hops` within a deadline, and answers `{:ok, status, body}`, `{:left, status}`, `:looped` or `{:error, reason}`.
- It reads a body only when asked: none for `serves/3`, the first chunk for a linked asset (empty or not), and up to 2 MB for the page whose links are read. It stops the response once it has what it needs.
- `links_served/2` names a loop the way `serves/3` does.

## Non-Goals

- `Probe.linked/1` and `Lagrange.Hosting.Routing.SnapshotCapture`'s link reading, which answer different questions (assets a page needs, against pages a snapshot keeps).
- The publish phases' capacity waits, owned by `wait-for-room-instead-of-rolling-back`.
- `Lagrange.Http.request/3`, which drops the headers of a 3xx and so cannot follow a redirect.

## Impact

- `packages/lagrange_hosting/lib/lagrange/hosting/probe.ex`.
- `packages/lagrange_hosting/test/lagrange/hosting/probe_links_served_test.exs`, `sandbox_probe_test.exs`, `completion_redirect_test.exs`.

## Consumers

- RESHER: takes hosting through `config/config.exs` for its published sites; a streaming route no longer holds a publish.
  Cost: none, no call change.
  Escape hatch: none needed.
- Axonn: its generation gate and publish smoke call `Probe.serves/3` and `links_served/2`; the same answers, and a streaming route no longer hangs them.
  Cost: none.
  Escape hatch: none needed.
