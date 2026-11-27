## Context

`Eviction.idle_for?/2` compares a sandbox's `last_request_at` and
`state_changed_at` with now minus the window. A window of 0 makes every
running sandbox a candidate, so on an over-subscribed gateway each start
stops the sandbox that started just before it.

## Decisions

### D1. One floor under both windows

`idle_ms/0` and `production_idle_ms/0` answer `max(window, floor)`. The floor
is its own key, `:evict_floor_ms`, so an operator who sets either window to 0
still gets it, and a window longer than the floor still decides. Alternatives
rejected: refusing a window below a minimum at boot (fails the operator's
deploy over a value the platform can tolerate); a per-sandbox "recently
started" flag (a second clock beside `state_changed_at`).

### D2. 5 minutes by default

Long enough for a start to come up and serve the request that woke it, and
for a visitor's next pages to land, so a site that started is not the next
one stopped; short against the 10-minute preview window and the 24-hour
production window, which keep deciding by default. It equals the gateway
sampling round (`deployment/FR-035`), so a re-warm round never meets a
sandbox the previous round started.

### D3. No new waiting path

A start that finds nothing evictable already falls to `{:ok, :waiting}` in
`Lifecycle.mechanism_start/2`, which queues `AwaitCapacity`; that job
snoozes for `Placements.recheck_in/1` (1 to 30 s) and is woken early when a
placement is released. It does not spin.

### D4. `rewarm/0` unchanged

It queues a start only while `Placements.room_for?/1` holds for the round's
total plus the spare, which needs no eviction. A queued start that finds the
room taken goes through `make_room`, which obeys the floor.

## Risks

- A gateway full of sandboxes started within 5 minutes refuses to evict for
  up to 5 minutes, and a start someone waits on waits that long. That is the
  intended trade: one wait instead of no site at all.
