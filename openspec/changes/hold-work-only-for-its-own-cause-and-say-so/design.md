## Context

See proposal.md, Why. The code as of `15fa393ef`:

- `Lagrange.Loop.StreamCost.judge/3` counts `parked = Enum.count(window, &(&1.kind != "closed"))`
  over the last `cost_window` events of kinds `closed`, `verdict` and
  `harness_fault`. Every `verdict` event with `"verdict" => "waiting"`
  counts, whatever the ask says. `place/3` writes only `stream:<name>`
  with `lifts: "resume --stream NAME"`. It calls neither `Inbox` nor
  `AskStream`.
- `Lagrange.Loop.Store.Hold` has `target`, `reason`, `by`, `lifts`
  (free text), `lifted_by` and `lifted_at`, and no time or condition
  field. Seven code paths place a hold: `pause` (`all`, in
  `Mix.Tasks.Lagrange.Loop`), `PriorityHold` (`unprioritized`),
  `StreamCost` (`stream:`), `Spend` (`change:`), `LimitHold` (`limit:`),
  `Staging` (`staging`) and `VerdictReact` (`all`, env red). Only
  `LimitHold` ends by itself (`lifts: "itself at <time>"`, read in
  `until/1`). Only `Spend` and `VerdictReact` call `Inbox.alert/3`.
  `Staging` opens an item for a failed deploy.
- `Lagrange.Loop.Watch.blocker/4` writes "ID, which has no open task and
  is not archived" into the wait reason of each dependent. A change whose
  code loop ever ran is in `ran/2`'s set and is not started again, so
  nothing archives it. `Finish.archive/2` (`openspec archive CHANGE --yes`,
  obligation lock, one commit) exists and is used only after a review pass
  in `Runner.archive/3`.
- `Lagrange.Loop.Tasks.attended/1` skips `{person: ...}` and `(attended`
  only. `task.markers` already parses every `{key: value}` marker.
- The closing note schema (`Lagrange.Loop.Prompt`) has a free-text
  `blocked`. `Runner.park_kept/6` writes it into the ask as
  `blocked: task ID: TEXT`.
- `Lagrange.Loop.AskStream` appends `ask` and `closed` rows to the host
  verdict stream in one JSON line under 4 KiB each.

## Goals / Non-Goals

Goals: every hold has a visible owner, age and end; the breaker blames
only a task's own failures; a task that needs an absent machine costs
nothing. Non-goals are in proposal.md.

## Decisions

### D1. The archive run is a plan-run sibling, not a code loop

The watch adds a third start kind, `archive`, beside `code` and `plan`.
It cuts a worktree from the base, calls `Finish.archive/2`, runs the
commit gate and hands the commit to `Land` as `PlanRun` does
(`coding-loop/FR-032`). There is no agent turn and no review: every task
was already checked, and the change is on the base, so it passed the
landing. The owner's standing grants name archiving finished changes, and
this rule does only that. Alternative: give the action to the steward
(`coding-loop/FR-365`). Rejected, because a fixed rule needs no policy and
the steward is not built. Alternative: reuse a code loop with zero tasks.
Rejected, because `ran/2` keeps the watch from starting it, and changing
that would restart failed changes too.

The run is keyed by `{change, base commit}` in the loop table, so a failed
archive does not retry on the same base commit (FR-441/S3).

### D2. The cause is claimed by the agent and confirmed by the loop

`blocked_on` and `blocked_ref` join the closing note schema. The runner
confirms the claim from facts the loop already reads: the base's change
list for `dependency`, `Decide.addressee/2` for `person`, and the two
resource lists for `machine`. An unconfirmed claim becomes `task`. This
way an agent cannot empty the breaker by claiming a cause. Alternative:
classify the ask text with patterns. Rejected, because the pattern set
would grow with every product's wording.

### D3. A resource catalogue in the product, presence in the host profile

`loop: [resources: [name: "description"]]` in `.gatehouse.exs` declares
what a task may need. `resources: [name]` in the host profile
(`coding-loop/FR-140` keeps host-specific values there) says what this
host has. A RESHER host with a 1C stand lists `onec_stand`, and the loop
host lists nothing. The `{needs:}` skip reuses the FR-235 path in
`Tasks.pick/2`, so `status`, the withdraw of `coding-loop/FR-248` and the
`waiting` end come for free. The resource item has the key `resource:R`
and is revised in place, as the `wait:` items of `Inbox.waits/2` are.

### D4. The breaker window filters by cause, then picks its target

`tasks/3` keeps `closed` events, and `verdict` and `harness_fault`
events whose `cause` is `task` or missing. A missing cause is read as
`task`, so old rows keep counting as before. `judge/3` groups the own
parks by `change`. When one change owns more than half of them, it places
`breaker:<change>`, the target `Hold`'s moduledoc already reserves. The
watch's `StreamCost.held/2` reads `breaker:` holds into `ctx.changes`
beside the spend holds.

### D5. Hold conditions are two columns and one rule

`expires_at` (time) and `until_load` (float) join `Hold`. `lifts` stays
the human text. A new `Lagrange.Loop.HoldLift.due/2` runs at the top of
`Watch.ticked/3` and lifts each active hold whose `expires_at` is past or
whose `until_load` is at or above the 5-minute load average. The load
comes from the reader `coding-loop/FR-431` uses. `LimitHold` keeps its
own reader, and `expires_at` is also written for it, so one rule lifts
both. The breaker's half-open state is a `breaker_half_open` event
written at an expiry lift. `StreamCost.check/3` reads it to place the
hold at once on the next own park, with twice the last expiry.

### D6. One writer for hold visibility

`Lagrange.Loop.Holds.place/2` and `lift/3` wrap the `Hold` actions. They
open or close the `hold:<id>` item and append the `hold` or
`hold_lifted` row through `AskStream.append/1`. Each of the seven
placers moves to it, so the rule is enforced in one place: a test lists
the modules that call `Ash.create!(Hold, ...)` directly and expects only
`Holds`. `LimitHold` passes `item: false`.

### D7. Orchestrator holds lift themselves; person, spend and env holds may stay

An orchestrator hold without `--for`, `--until` or `--until-load` is
refused (FR-444/S3). A person's hold, the spend hold
(`coding-loop/FR-282`) and the env hold (`coding-loop/FR-355`) may hold
until resumed, and each keeps its open item (FR-445). Rationale: the
orchestrator holds for load or for a window, which is a condition it can
name, while a person's or a red env's reason ends only by a decision.
Decided by the owner, 2026-11-14 (standing permission 13).

### D8. The breaker hold expires after 6 h, doubles on a half-open re-trip, at most 48 h

`breaker_hold` defaults to 6 hours. After it expires, the first own park
places the hold again for twice the last expiry, capped at 48 hours, and
the first close re-opens the window (FR-031/S6). Rationale: an expiring
hold spends at most one run to learn the stream still fails, and doubling
bounds a stream that keeps failing to a few runs a week. Decided by the
owner, 2026-11-14 (standing permission 13).

### D9. A resource counts only when the product's settings declare it

`{needs: R}` and a `machine` cause count only when `loop: [resources:]`
in `.gatehouse.exs`, an allowlist the person owns, declares R. An
undeclared name does not hold the task: the task runs and its park counts
as the task's own (FR-442/S2, FR-443/S4), and the new check
`Gatehouse.OpenSpec.NeedsMarkers` in `mix gatehouse.openspec.check` fails
on the marker (FR-443/S5). Rationale: an agent can write a marker or a
cause, but only a person can add a name to the allowlist, so naming a
machine cannot empty the breaker. Decided by the owner, 2026-11-14
(standing permission 13).

## Reuse record

- `Lagrange.Loop.Finish.archive/2`: adopted for the archive run.
- `Lagrange.Loop.PlanRun` and `Lagrange.Loop.Land`: adopted for the
  worktree and the landing of a runner commit.
- `Lagrange.Loop.Tasks.pick/2` and its `attended/1` path: extended with
  `{needs:}`.
- `Lagrange.Loop.Inbox.open/2`, `revise/3` and `close/3`: adopted for the
  `hold` and `resource_wait` items.
- `Lagrange.Loop.AskStream`: adopted for the stream rows. Its `append/1`
  becomes public.
- `Lagrange.Loop.LimitHold.until/1`: its lift-at-time rule is generalised
  in `HoldLift`.
- `Lagrange.Loop.Decide.addressee/2`: adopted to confirm `person`.
- `mix gatehouse.heavy` and the steward draft: considered and not
  adopted (D1).

## Risks / Trade-offs

- [An orchestrator sets `--for 1d` everywhere] → the item shows the age
  and the end, and the idle-host item of `coding-loop/FR-431` still opens.
- [A resource is declared but never provided] → its person item stays
  open with the count, which is the honest state.
- [Old park events have no cause] → they count as `task`, as today, so
  the first window after the upgrade is no laxer.
- [Archive on a base that moved] → the landing queue re-applies the
  commit or refuses it, as for a plan commit.

## Migration Plan

One migration adds two nullable columns to `holds`. Active holds keep no
condition: a person's stays until resumed, and an orchestrator's or the
loop's gets a `hold` item when the watch first reads it. Rollback: drop
the columns, and the old code ignores the new event fields.

## Evidence

MEASURED 2026-11-14 (orchestrator's report, RESHER loop host): change 09
on `main` with every task ticked and no archive held 10, 11 and 12 for
hours; the streams `core` and `V` were held over `park_ceiling` by parks
on a missing 1C stand and on unlanded dependencies; `pause --unprioritized`
placed at a load of 133 stayed for hours at a load of 7 on 16 cores;
RESHER change 91 group 9 took about 17 CPU hours on tasks that need a live
external system, and 34 more changes hold `--stand` or `--record` tasks.
MEASURED 2026-11-14 in this repository at `15fa393ef`: the seven hold
placers and their behaviour listed in Context. Records:
`docs/agents/measurements.md`.

MEASURED 2026-12-06 by the orchestrator (brief of lane lgconveyor-1206):
RESHER holds 760 SCR files in open changes and made 143 commits about SCRs
or change requests in the 7 days before, each a task stopped mid-flight on
a spec not doable as written; in this repository at `baca39ef6`, 110 open
changes hold an `scr/` directory. The owner's goal the same day (translated):
"an endless coding conveyor with no stops". Every stop class needs an exit
that lifts by itself or holds only its own task; the steward rules for
machine causes, stale asks and auto-resume are lane lgroutine-1206's, and
the stop at approval instead of in flight is the draft
`rehearse-a-change-before-it-is-approved` (`coding-loop/FR-2113`,
`coding-loop/FR-2114`).
