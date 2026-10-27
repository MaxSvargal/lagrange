# ADR 0001: stage dispatch stays synchronous, and is bounded rather than made asynchronous

- **Status:** accepted, amended twice (below)
- **Date:** 2026-08-24
- **Amended:** 2026-09-14 by `make-adding-an-agent-a-declaration`. The stage
  now runs under `Task.Supervisor` on `Axonn.Agents.StageSupervisor` and is
  bounded with `Task.yield/2`. `Jido.AgentServer.call/3` is gone.
- **Amended:** 2026-09-15 by `let-the-build-run-long-and-hear-you`
  (`agents/FR-090`). "The bound is derived, not chosen" no longer holds.
  `Axonn.Agents.StageClock` asks two separate questions: the silence deadline,
  which resets on output, and a stage ceiling, which does not. Dispatch is
  still synchronous, and that half of this decision stands.
- **Produced by:** `fix-stage-dispatch-and-terminal-honesty`, design decision D1
- **Applies to:** `Axonn.Workers.RunStageWorker`, `Axonn.Agents.Roles.Model`,
  `Axonn.Agents.Runtime`

## Context

`Axonn.Workers.RunStageWorker` dispatches a stage with
`Jido.AgentServer.call/3` and waits for the answer in the Oban job. The call
took `Jido.Config.Defaults.agent_server_call_timeout_ms/0` — 5 000 ms — because
the worker passed no timeout of its own.

MEASURED on run `01a032e4-4059-73c4-b2ed-7872da68007a`, Oban job 2363: a
designer stage makes two CLI model calls and takes about 20 s, while
`Lagrange.ModelAccess.Backend.DelegatedCli.no_output_deadline_ms/0` puts the
platform's own tolerance for silence at 600 000 ms. The job exited on
`GenServer.call`, the invocation behind it kept running, and the retry that
followed collided with the orphan and killed a run whose work was succeeding.

So the 5 s bound was never protecting the queue. It was killing the work, and
the queue paid for the orphan anyway.

## Decision

The worker passes an explicit timeout derived from the driver's own deadline
plus a margin for the bookkeeping around the model calls, through one function
rather than a number written at the call site. Dispatch stays **synchronous**:
the job waits, and the Oban slot is held for as long as the stage may take.

## Alternative considered, and rejected for this change

**Cast the signal and let the run row be the truth.** The worker would enqueue
the stage, return immediately, and the stage would report its own completion;
nothing would wait, and no slot would be held.

This is the better end state, and it is what `Axonn.Agents.Runtime`'s moduledoc
already claims — *"a parked run holds no agent process, no Oban job and no queue
slot"* — which is false today for a running stage.

It was rejected **for this change** rather than on the merits. Closing a stage
lives in the worker: `finish_stage`, then `settle`, then the handoff that
enqueues the successor. Moving to asynchronous dispatch means redesigning the
pipeline's terminal bookkeeping — who closes the stage, who settles the run, and
what happens when the reporting message is the thing that goes missing. That is
a coupled change of its own, and arriving mixed into a bug fix is how the fix
stops being reviewable.

## Consequences

**Accepted cost.** An Oban slot on the `agent_runs` queue is held for up to the
driver's deadline. A stage that hangs for 600 s occupies a slot for 600 s. That
is what the platform already promised by declaring a 600 s deadline; the
previous 5 s bound bought nothing back, because the abandoned invocation went on
holding a CLI child, a run directory and the run's `:global` home lock after the
job gave up on it.

**The bound is derived, not chosen.** `Axonn.Agents.Roles.Model` computes it
from `no_output_deadline_ms/0`, so raising the driver's tolerance raises the
dispatch bound in the same edit, and the two cannot drift into the shape that
produced the defect.

**What the bound is not.** The driver's deadline measures *silence* and resets
on every byte, so an invocation that keeps streaming can legitimately outlive
any number derived from it. This bounds a stage that stopped answering; it is
not a promise about one that is still talking.

## What would trigger revisiting this

- **Slot pressure that is real rather than theoretical.** Concurrent runs
  approaching the `agent_runs` queue limit while stages sit waiting, or a
  measured queue wait attributable to held slots rather than to work. That is
  the argument for the asynchronous shape, and it is the number to bring.
- **The terminal bookkeeping moving out of the worker for another reason.** If
  `finish_stage`/`settle` ever leave `RunStageWorker`, the coupling that
  rejected the alternative is gone and it should be reconsidered on its merits.
- **A driver whose deadline is much larger.** The trade is comfortable at 600 s
  and would not be at an hour.

Until then, `Axonn.Agents.Runtime`'s claim about parked runs stands for parked
runs and not for running stages, and that difference is stated here rather than
left for the next person to discover from a queue graph.
