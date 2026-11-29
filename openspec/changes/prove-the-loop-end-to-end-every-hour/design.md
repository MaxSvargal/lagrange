## Context

The health pass (`coding-loop/FR-1616`) is the one place the loop host turns a broken state into an alert for the orchestrator. Its checks look at one part each (the steward log, failed units, ticks, asks, accounts, disk, waste); none follows one change along the whole path, and none is a service level with a bound. This change adds both as findings of the same pass, read from records the stages already write, so no stage gets new writing code.

## Design in five lines

1. A canary repository (a loop repository row, mirror made by the loop_host role) holds one fixed change whose one task writes a time into `canary.txt`.
2. An hourly timer reopens that task with a `canary: start TIME` commit, unless the last round is still open.
3. The loop picks it, a coder turn ticks it on whichever account has room, the gate runs on the check host, the train lands it and the steward reads the repository.
4. The health pass reads each stage's time from the mirror, the loop database and the steward log, and finds one alert `canary:STAGE` for the first stage over its fixed bound.
5. The same pass reads six host SLOs, one number and one bound each, and finds `slo:NAME` on a breach.

## Decisions

### D1: stage times from existing records

| Stage | Record | Bound from the stage before |
|---|---|---|
| started | newest `canary: start` commit on the mirror's main | 2 h since the start, once a round finished |
| picked | first task run of the canary checkout since the start | 15 min |
| coded | first `turn` event since the pick | 45 min |
| gated | first green `gate_run` routed `remote` since the turn | 45 min |
| landed | first `train_landed` event since the gate | 60 min |
| seen | first steward decision-log row of the repository since the landing | 60 min |

A green gate routed `local` does not count: a check that fell back to this host is the failure the canary looks for. The bounds are module attributes, not settings.

### D2: one finding per round

Only the first late stage is found; the later ones are its consequence. The timer leaves an open round alone, so a stuck stage stays found instead of being reset every hour.

### D3: the SLOs

| SLO | Number | Bound | Record |
|---|---|---|---|
| `green_to_landed` | longest `lead_s` of the landings of the last 24 h | 7200 s | land store `log.jsonl` per loop checkout |
| `oldest_queued` | age of the oldest queued train entry | 7200 s | land store `queue/*.json` |
| `check_host_idle` | time an open `load:` hold has held turns since the later of its start and the newest remote `gate_run` | 1800 s | loop database holds and events |
| disk | free share of each health path | 10 % | the existing disk floor (`coding-loop/FR-1659`) |
| `steward_answers:REPO` | `ok` results per repository named in the steward log in 24 h, checkout rows aside | at least 1 | steward decision log |
| `stuck_sessions` | running task runs with no event for over 1 h | 0 | loop database |

The disk SLO reuses the existing check: a second disk check would be a duplicate.

### D4: opt-in flags

`findings/1` checks the canary only with `:canary` and the SLOs only with `:slo`, so its other callers and their fixtures keep their findings; the role's health service passes both.

### D5: the canary repository through the role

The orchestrator adds a `lagrange_loop_repos` row (name `canary`, its branch, a watch) and sets `lagrange_hourly_canary_repo: canary`; `mirrors.yml` creates `/srv/git/canary.git`, `hourly_canary.yml` seeds it once with the fixed change and installs the timer. Nothing is made by hand.

## Draft for the person: an error budget (not implemented)

Proposed rule, for the person to approve or reject: when one SLO of D3, or a `canary:` alert, stays open for 24 h, new feature lanes stop and the breach is fixed first. A feature lane is a lane whose change is not the fix of an open `slo:` or `canary:` alert. The orchestrator would read the open alerts' age from the inbox before starting a lane and start only fix lanes while one is over 24 h. Open questions: whether RESHER lanes stop for a Lagrange-only SLO; whether a breach the person accepted (a known slow check host) pauses the budget. Until approved, the rule is (unenforced).

## Risks

- The canary repository needs a gate on the check host and a steward policy entry; both are inventory settings the orchestrator converges, named in the person file of the lane report.
- The land stores of the loop checkouts are read as the steward; an unreadable store gives no number rather than a finding.
- Landings made outside the loop's land store (the orchestrator's train queue bridge) do not appear in `green_to_landed` or `oldest_queued`.

## Evidence

- MEASURED 2026-11-29 07:30Z on 130, loop database `lagrange_loop_dev1` read in a read-only transaction: 20 task runs running, 12 of them with no event for over 1 h (`stuck_sessions` 12, bound 0); an open hold `load:/home/dev1/loops/_loop/turns` since 07:30:02Z and the newest remote `gate_run` at 07:05:54Z (`check_host_idle` 25 s, bound 1800 s); 52 `gate_run` events routed remote and 16 routed local in 24 h.
- MEASURED 2026-11-29 on 130: the land stores `/home/dev1/loops/lagrange/.git/lagrange/land` and `/home/dev1/loops/resher/.git/lagrange/land` hold no queued entry, and their newest landings are 2026-11-23T11:59:54Z (lagrange) and none (resher): `green_to_landed` and `oldest_queued` have no number in 24 h, because the trains of these days landed through the orchestrator's queue bridge, outside the store.
- The health pass's checks and their keys: `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:141`; the steward drought it already finds for all repositories together: `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:245`.
- A landing's lead from its queueing: `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:412`.
- The gate route recorded per run: `packages/lagrange_loop/lib/lagrange/loop/runner.ex:3872`.
- The owner's question of 2026-11-29 (translated): how to make the platform and the loops stable, predictable and reliable.
