## Context

`Gatehouse.OpenSpec.TaskLedger.judge/5` reads each touched `tasks.md` at
the base and in the working tree. A task present in both whose text
differs is a finding (`kept/4`). `Gatehouse.Actor.outcome/3` turns the
findings into an error for `:agent` and a warning for anyone else.

`Gatehouse.OpenSpec.PersonQueue` already reads SCRs: `scr/*.md` under
each change, `Covers:` lines as anchors `<tasks path>#<n>`, and an SCR as
decided when it has a `Decision:` line or `Status: accepted | rejected |
withdrawn | superseded | applied`. "Decided" there includes rejected,
which must not sanction a rewrite.

## Decisions

### D1. Accepted, not decided

An SCR sanctions only when it is accepted: a line matching
`^Decision:\s*accepted` or `^Status:\s*(accepted|applied)\b`, case
insensitive. `Status: decided` alone, or a rejected, withdrawn or
superseded SCR, sanctions nothing. `Gatehouse.OpenSpec.Scr.accepted?/1`
and `covers/1` hold the reading; PersonQueue keeps its wider "decided"
rule for the queue.

### D2. The base decides for an agent

The sanctioned anchors are computed once per run:

- for `:person` and `:runner`, from each SCR as the working tree holds it;
- for `:agent`, from each SCR as the base holds it (`Gatehouse.Base.show/3`),
  read at the paths the working tree lists. An SCR the base lacks, or
  holds unaccepted, sanctions nothing for an agent.

So an agent that writes a new SCR, or appends a `Decision:` line to an
open one, and rewrites the task in the same diff, still blocks. A rewrite
the orchestrator accepted and committed before the agent's branch left
the base passes.

### D3. Only the text check consults it

`kept/4` drops a text-change finding whose anchor is sanctioned. The
lost-task and tick findings ignore SCRs.

## Risks

- An agent with `GATEHOUSE_ACTOR` unset is a person here. That is true of
  every diff check today; hooks own it.
- An SCR's `Covers:` may name a task in another change. That is allowed:
  the three SCRs on `lane/wave-risks` each cover their own change, and a
  cross-change cover is still an accepted decision about that task.
