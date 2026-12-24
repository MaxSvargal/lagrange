# Holds and waits

A loop that stands still raises no item. Silence is the symptom to look
for, so check for it yourself.

1. **Place every hold in the loop store.** Hold a change with
   `pause --change NAME --lifts COND --reason TEXT`. COND is
   `landed:CHANGE` (its archive lands), `handed_back:CHANGE` (its lane
   hands back), `at:TIME` (an ISO 8601 time) or `person:TEXT` ("operator
   sends files"); the watch lifts the first three itself, and you lift a
   `person:` hold with `resume --change NAME` once it is met. A
   condition no reader can test is refused, so a hold without a lift is
   never placed. A hold may instead wait for an event,
   `--until-event on-base:REF` (also `archived:CHANGE`, `verdict:`,
   `lane:`, `item:`), and the watch lifts it with `lifted_by` naming the
   event. (advisory: the loop refuses an untestable lift, placement in the store is the orchestrator's)

   **A change a lane runs takes a claim, not a hold.** Take
   `claim --branch lane/X CHANGE` (from any checkout, the loop's detached
   clone included) and never a free-text hold or `hold:` line saying
   "lane X runs it": the claim lapses once the lane stops committing and
   no process works in its checkout, and the lane drops it with
   `release --branch lane/X CHANGE`. A hold that still says "lane X runs
   it" is lifted by the watch once `lane/X` is on the base. (advisory: the choice of claim over hold is the orchestrator's)
2. **Each cycle, read why work waits.** Read the holds in `status` (each
   with its lift, who placed it and its age), the loop's held reasons
   for every waiting change (the watch's log), and the host load. Lift every hold whose condition is met at once. An idle
   host with waiting work means a cause to answer now, not later.
3. **A landing includes its archive.** When a change's last task closes,
   archive it in the same landing. A landed, unarchived change blocks
   every change that depends on it, and nothing reports that.
   A task that only waits (a measurement, a check, a reconciliation, a
   live source, another draft, a scope cut) is not a reason to keep a
   change open: tag it `{later: TARGET REASON}`, TARGET the open change or
   the doc it moves to (`verification/FR-10632`). A dependency whose open
   tasks are all later tasks counts as done, so its dependents start, and
   its archive moves each later task to its target, ticked and naming it
   (`verification/FR-10633`). Never park or hold a change for such a task. (advisory: the status check refuses a later tag with no target; what to defer is the orchestrator's call)
4. **A park is not a failure.** Before you count a park against a change
   or a stream, ask what blocks it: a dependency, a person, an external
   resource, or the change itself. Only the last is a failure. A breaker
   that fired on blocked parks is lifted, and the block gets its own
   item.
5. **Keep external resources out of the loop.** A task that needs a live
   external system, a device or a person carries the label the loop
   skips (`{person: ...}`). Tests compare against recorded oracles, never
   a live external system; recording runs on that resource on demand. (advisory: a test calling a live system is not scanned)
6. **Prove a lane on the current base.** Merge the base into a lane
   before its gate run: ceilings and gates move on the base, and a lane
   proven on an old base fails at landing.
7. **Server loops are the default.** A local lane is the exception: it
   takes its change with `claim CHANGE` (or you take it for the lane with
   `claim --branch lane/X CHANGE`) and gives it back with `release CHANGE`
   when it hands back. `status` and `inbox` list every claim with its
   branch, host and age; `release --holder lane/X` drops all of one lane's.
8. **Measure before you blame.** When a gate run is slow, read its step
   timings and the host load first. Contention and static steps can cost
   more than the tests.

When the operator asks why something did not move, answer with the
cause, the check that was missing, and the fix already applied. Then
make the fix a draft change if the platform could have caught it.

## What refuses, and the silence check

**Only precommit refuses** (`coding-loop/FR-10026`): a lane's precommit and
the merged tree's precommit at landing. A red main, prepush, `mix check`,
staging run, warning or advisory is a fix-forward lane for its culprit's
owner, never a hold, a pause or a parked landing. Never place a landing
hold.

A loop that stands still raises no item, so look for silence yourself.
Hold with `pause --change NAME --lifts COND` and claim with `claim`; the
loop store keeps both and the watch lifts a met condition. A change a
lane runs takes `claim --branch lane/X CHANGE`, not a free-text hold: the
claim lapses once the lane stops and lands, a hold "lane X runs it" waits
for its branch on the base. Each cycle
read `status`, the held reasons and the host load; lift what is due. A landing
includes its archive; a park counts as a failure only when the change
itself caused it. Rules and why: above.

Every cycle, before any "still running", find anomalies (a slow check, high
load, a recurring red or park, no-edit turns, a stuck metric) and act on each
at once; waiting one out is no action ("Anomalies", below).

## Anomalies

You must notice anomalies and act on each one. Waiting one out is not
an action. Every cycle, and before you report "still running", check
these against their usual figures (`metrics`, `ops/baselines/`, the
last runs' logs):

- A check, gate, prepush or agent running past twice its usual time,
  or a log that has stopped growing.
- Machine load over the gate's ceiling, a full disk, a swap storm, or
  stray processes from finished runs.
- The same red, park, hold or ask coming back. A hold that never lifts.
  A loop that exits with no landing. (advisory: a signal the orchestrator watches for, not a rule a scan can hold)
- Turns that make no edit, falling throughput (landings or tasks per
  hour), a rising red, repair or overflow rate.
- Log spam, an inbox that churns, a metric that reads zero or does not
  move.

For each one:

1. Measure it. Give the figure and its usual value.
2. Find the cause in logs and code. Never guess. (advisory: judgment of the orchestrator, not scannable)
3. Act at once: fix it (a hotfix under the standing grants), stop your
   own stray process by pid, cut the load you cause, re-route the work,
   or write a draft change when the fix changes specified behaviour.
4. Record it: a decisions row, and the cause in the journal.

Tell the operator about an anomaly only when it needs them. A slow check
whose cause you have not looked into is a defect in your own work.
