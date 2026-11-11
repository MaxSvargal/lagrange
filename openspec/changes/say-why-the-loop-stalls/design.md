## Context

`Watch.tick/2` reads the base and then runs, in order: `orphans/2`,
`Inbox.withdraw/2`, `live/1`, `claimed/2`, `ran/2` with `exhausted/3`,
`decide/2`, the starts, `Inbox.waits/2` and, when nothing started and no
loop is live, `Inbox.digest/4`. `Inbox.waits/2` already keeps one `wait:`
item per waiting change, deduplicated by key and closed when the change
stops waiting. `Inbox.notify/3` runs `on_wait`. `Status.red_main/1`
reads the mirror's red marker.

Three gaps produce the silence:

1. `dependency_reason/1` names the open dependency and not why it is
   still open.
2. `ran/2` puts every change whose code loop ended (other than through
   orphaning) into `ctx.ran`, and `decide/2` drops those changes before
   it builds `waiting`. A loop that ended `failed` or `stalled` leaves its
   change in no list.
3. `alive?/2` returns `true` when `systemctl` exits non-zero, so a loop
   whose unit cannot be read stays live, keeps its claim and suppresses
   the digest.

## Decided

- **D1. Root causes in `decide/2`, which stays pure.** `dependency_reason/2`
  takes `by_id`. For each open dependency X it names X's own state:
  - `tasks == 0` and not archived: "X, which has no open task and is not archived"
  - status `nil` or `"draft"`: "X, a draft"
  - X itself waits: "X, which waits on Y", followed to the first such
    cause and guarded against cycles.

  `ctx.ended`, a map from change to `{loop_id, outcome, at}` that `ran/2`
  returns for loops ended `:failed` or `:stalled`, adds
  `{change, "its loop L ended OUTCOME at T; the watch does not start it again"}`
  for each approved change. A claim held by the watch's own loop whose
  liveness is not confirmed (D3) reads "claimed by loop L, whose unit U
  is STATE". The `wait:` items carry these reasons unchanged, so they
  need no new item kind.
- **D2. Stall as an episode item.** After `Inbox.waits/2`, `Health.stall/3`
  (a new module in `lagrange_loop`) computes `since`, the latest of
  these times:
  - the last `watch_started` event
  - the last `loop_ended` event
  - the opening of the oldest open `wait:` item

  It treats the tick as stalled when all of these hold:
  - nothing started or was planned
  - `waiting` is not empty
  - no live loop is confirmed alive (D3)
  - `now - since >= stall_minutes`

  While stalled, it opens one item with kind `stall`, addressee
  `orchestrator` and key `stall:<since>`. Its reason lists each waiting
  change and cause, and the red base when D5 holds. `data` holds
  `since` and the list. Only when the item is new, it calls
  `Inbox.notify/3` with `%{"kind" => "stall", ...}` and prints
  `warning: the loop is idle with work since T: N changes wait` on the
  watch's standard error. While not stalled it runs
  `Inbox.close(root, "stall:")`. The closed item's `closed_at` ends the
  episode.
- **D3. Confirmed liveness.** `alive?/2` returns `:alive`, `:dead`
  or `{:unknown, text}`:
  - `:alive` when the unit is active or the pid answers
  - `:dead` when `systemctl` answers with an inactive or failed state
  - `{:unknown, text}` when `systemctl` exits non-zero

  `orphans/2` acts only on `:dead`, so a passing `systemctl` failure ends
  no loop. An unknown loop stays live and keeps its claim, but it does
  not count as progress for D2. When the unit stays unreadable, the
  stall item names it after `stall_minutes`. A long gate in a unit that
  `systemctl` reads as active counts as progress, so a two-hour prepush
  raises no alarm.
- **D4. A dead unit is a failed unit.**
  1. For a unit owner that reads `:dead`, `orphans/2` reads
     `systemctl --user show -p Result -p ExecMainStatus` and
     `journalctl --user -u UNIT -n tail_lines -o cat --no-pager`. Both
     are allowed to fail; a failed read records `"unavailable: TEXT"`.
  2. It adds `unit`, `result`, `status` and `tail` to the `orphaned`
     event, finishes the loop `:failed` as today, and calls
     `Claims.release/3` for each of the loop's changes with the watch's
     claimant.
  3. `ran/2` limits the run of orphaned loops by owner. A unit-owned run
     is limited to `unit_retries + 1` loops. Any other owner keeps
     `@orphan_limit` from `coding-loop/FR-015`.
  4. `exhausted/3` gives the unit case addressee `orchestrator` and the
     tail in `data`, and calls `Inbox.notify/3` once, when the item is
     new.
- **D5. Red base as two transitions.** `Health.red/3` reads
  `Status.red_main/1` on each tick and compares it with the newest
  `base_red` or `base_green` event:
  - Red now, with no red event as the newest: record
    `base_red %{"sha", "why"}`.
  - Green now after a red event: record `base_green` and close `red:`.
  - Red for `red_minutes` or more since that `base_red`: open one item
    with kind `red_base`, addressee `orchestrator` and key `red:<sha>`.
    Its reason names the sha, the time it turned red, the why (a log
    path or a reason), and `git rev-list --count green..BASE` when
    `green` exists. A new item calls `Inbox.notify/3` once.
- **D6. Config.** `loop: [health: [stall_minutes: 30, red_minutes: 120,
  unit_retries: 1, tail_lines: 40]]` is validated like `staging:`. A
  minutes key may be `nil`, which turns its item off.
  `unit_retries` and `tail_lines` are non-negative integers. Only
  `Lagrange.Loop.Config` reads them, and the watch passes the loaded
  section down.
- **D7. Metrics.** `Status.health_metrics(root, days)` reads, for the
  last `days` UTC days (default 7):
  - **idle with work:** the time `stall` items covered, from `data.since`
    to `closed_at` or now
  - **red base:** the time between each `base_red` and the next
    `base_green`, or now
  - **failed units:** `orphaned` events with a `unit`
  - **parked changes:** the distinct changes with an item of kind
    `orphaned` or `question`, or a `finish_parked` event
  - **interventions:** `intervention` events

  Each period is split at day boundaries. `mix lagrange.loop metrics`
  prints one row per day and a total row, and `--json` prints the same
  as a list of maps. A day whose interventions, stall time and failed
  units are all zero is marked `unattended`.
- **D8. Interventions.** `Mix.Tasks.Lagrange.Loop` records
  `intervention %{"command" => ...}` for `answer`, `release --force`,
  `pause` (all three forms), `resume` (all forms) and `run` without
  `--loop`. That is one line in each clause.

## Reuse record

| Candidate | Use |
|---|---|
| `Lagrange.Loop.Inbox.open/2`, `close/3`, `waits/2` | Reused. Keyed dedup and withdraw for every health item. The `wait:` items carry the root causes. |
| `Lagrange.Loop.Inbox.notify/3` (`on_wait`, `coding-loop/FR-010`) | Reused as the only notification channel. |
| `Lagrange.Loop.Inbox.digest/4` (`coding-loop/FR-025`) | Considered for the stall alarm. Not enough on its own: it is sent once per base commit and only when no loop is live, which is exactly what stayed silent in (b) and (d). It stays as it is. |
| `Lagrange.Loop.Status.red_main/1` (`coding-loop/FR-238`) | Reused as the red base signal. |
| `Watch.orphans/2`, `ran/2`, `exhausted/3` (`coding-loop/FR-015`, `FR-262`) | Extended with the unit result, the tail, the claim release and the per-owner limit. No parallel failure path. |
| `Lagrange.Loop.Claims.release/3` | Reused for the release. |
| `Store.Item` `inserted_at`/`closed_at`, `Store.Event` | Reused as episode and transition records. No migration. |
| host `alerting` role, `<product>-alert send` (`deployment/FR-044`) | Not called from the package, which names no product. A host may set `on_wait` to it. |

## Enforcement

Every rule is enforced at runtime in the watch tick and graded by the
scenarios of FR-271 to FR-275 in `packages/lagrange_loop/test`. The
config keys are enforced by `Config.validate/1`, which raises on an
invalid value.

## Risks

- **False stall during a long turn on a host without systemd** (the
  task path): a live loop owned by a pid that answers is `:alive`, so a
  stall needs every loop to be dead or unknown. No false alarm comes
  from a long turn.
- **A `systemctl` outage longer than `stall_minutes`** raises one stall
  item that names the unit as unknown. That is the wanted signal.
- **Overlap with other lanes.** `loop-autoarchive` and `loop-follow-base`
  edit `watch.ex` too. This change touches `decide/2`'s reasons,
  `orphans/2`, `alive?/2`, `ran/2` and `exhausted/3`, and adds two calls
  at the end of `tick/2`. A merge conflict there is expected and small.
