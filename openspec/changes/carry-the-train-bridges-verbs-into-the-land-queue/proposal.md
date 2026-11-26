## Why

The train queue that lands every lane today is not in any repository.
`/home/dev2/orch/trainq.sh` (1058 lines) and `/home/dev2/orch/lgtrain.sh`
(129 lines) on the loop host are 1187 lines of bash the orchestrator edits
by hand, with ten hand copies beside them as rollbacks
(`trainq.sh.prev-cheapapprove`, `trainq.sh.bak-rstrain-1125` and eight
more). A supersede is a file move plus an `events.log` line (design.md,
Evidence).

The approved change `keep-one-train-in-flight` moves the train itself into
the platform: one train per repository, the next train from every queued
entry, holds, requeues, express trains, approvals and rehearsals once per
train (`coding-loop/FR-848` to `FR-852`, `FR-870`), and it names the
retirement of `~/orch/trainq.sh` as the orchestrator's act after its task
4.2. `land-green-lanes-in-host-trains` has the watch start the lander
(`coding-loop/FR-598`, the daemon) and `keep-coding-while-the-train-proves`
enqueues converged loop branches (`coding-loop/FR-556`). What none of them
carries is the bridge's command surface that the orchestrator and every
lane brief use today: `add BRANCH --approve "C..." --rehearse "C..."
--note TEXT --priority loop`, `priority ENTRY loop`, supersede, and the
move of the entries the bridge holds when the platform takes over. Today
`mix gatehouse.land enqueue` takes only `[BRANCH] [--change CHANGE]
[--lane PATH]`
(`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.land.ex:8`). This
change is that gap, so the bridge can stop.

The owner approved the proposal on 2026-11-26 (translated: "Yes, apply
them all").

## What Changes

- **The queue verbs of the bridge (`coding-loop/FR-962`).** `mix
  gatehouse.land enqueue` takes `--approve "C..."`, `--rehearse "C..."`,
  `--note TEXT` and `--priority loop`, stored on the entry and read by the
  train's approvals and rehearsal set (`coding-loop/FR-852`, `FR-870`).
  `mix gatehouse.land supersede OLD NEW [--reason TEXT]` replaces an entry
  by another branch in its place in the queue, keeping its options, and
  writes one `superseded` row to the land log. `mix gatehouse.land
  priority BRANCH loop|none` moves an entry ahead of every entry without
  it, or back. `--rehearse` for a repository whose `land:` has no
  rehearsal is refused.
- **Taking over the bridge's entries (`coding-loop/FR-963`).** `mix
  gatehouse.land import --bridge DIR` reads the bridge's `queue/*.entry`
  and `held/*/` entries (`REPO`, `BRANCH`, `APPROVE`, `REHEARSE`, `NOTE`,
  `PRIORITY`), enqueues each queued entry once with its options in its
  order, lists the held ones as held with their reason directory, and
  prints what it could not read. A second run imports nothing.
  `status` names bridge entries not imported yet.

## Non-Goals

- The train's behaviour (forming, holds, bisection, express, approvals):
  `keep-one-train-in-flight`.
- Starting the lander: `coding-loop/FR-598`.
- Deleting or editing `~/orch/trainq.sh`: the orchestrator retires it
  after `keep-one-train-in-flight` task 4.2; this change gives it nothing
  left to do.
- The bridge's diagnostic verbs (`cheapcheck`, `rehsetcheck`, `seedbuild`,
  `warmsave`): the platform's cheap stage and rehearsal set replace them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-962` and `coding-loop/FR-963`.

## Impact

- `gatehouse_openspec`: `Gatehouse.OpenSpec.Land` (entry options,
  `supersede`, `priority`, `import`), `mix gatehouse.land`, the
  orchestrator skill's train section.
- Tests: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_queue_verbs_test.exs`
  and `packages/gatehouse_openspec/test/gatehouse/open_spec/land_bridge_import_test.exs`
  (new).

The app touched is `gatehouse_openspec`. No `lagrange_host` role and no
resource module is touched.

## Consumers

- The orchestrator (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md`):
  lane briefs name `mix gatehouse.land enqueue BRANCH
  --approve ...` in place of the `trainq.sh add` line.
- RESHER: enqueues through the same task once its `land:` section is
  committed (`keep-one-train-in-flight`, Consumers).

Cost: four entry fields, three verbs of one mix task.
Escape hatch: an entry enqueued without the new options behaves as today.

## Metric

- `bridge_lines`: lines of shell outside a repository that land lanes
  (`wc -l` of the bridge scripts). Baseline 1187 on 2026-11-26. Target 0
  one week after `keep-one-train-in-flight` task 4.2, falsified by a lane
  brief that queues through the bridge after that date.
- Hand edits of the bridge: 10 hand copies on 2026-11-26; target 0.

## Open Questions

- Keep `--note` free text or require a change name? Options: (a) free
  text, shown by `status`; (b) a change name. Recommendation: (a), the
  bridge's notes carry reasons a change name does not.
- Should `import --bridge` also move the bridge's landed history?
  Options: (a) queued and held entries only; (b) the history too.
  Recommendation: (a), the land log starts at the import and the bridge's
  `events.log` stays readable where it is.
