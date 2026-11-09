## Context

`decide/2` is pure over the base's rows and a context built by `tick/2`.
The pause (`ctx.paused`) is read from the `all` hold; the `staging` hold
is a row of the same table with its own target and lift command.

## Decisions

### D1. The hold is a row of `Store.Hold` with target `unprioritized`

Same table, same `place` and `lift` actions, `lifts:` set to `resume
--unprioritized`, scoped to the repository like the pause. No new
resource or migration. `Lagrange.Loop.PriorityHold` places, lifts and
reads it, as `Lagrange.Loop.Staging` does for `staging`. The generic
`resume` lifts only `all` holds and leaves this one, so a person who
lifts the pause does not drop the narrower hold by accident.

### D2. Plan runs follow the hold

A plan run is a loop that spends the agent's tokens on a change. A hold
that admits only prioritized changes while planning every draft would
spend them on the very work it is holding back, so `decide/2` plans only
changes with a priority while the hold is set. The cost: a draft with no
priority waits for a plan until a priority is set or the hold lifts. The
reason of a code start names the hold; a plan run has no waiting entry
today and gets none.

### D3. The check sits beside the pause in the cond

The skip is a clause after `ctx.paused` and before the other guards, so
a change that is held for the priority is not also listed as waiting on
a lock or the limit. The context key is optional (`ctx[:unprioritized]`
as a binary reason), so callers that build a context by hand are
unchanged.

### D4. Status and inbox

`status` opens with a `Holds:` block, one line per active hold of the
repository (any target), naming who set it, why and the command that
lifts it. The inbox needs no code: `Inbox.waits/2` records each waiting
change with the hold's reason.

### D5. A person's run ignores the hold

`run` never read the holds. The spec states it, and a test pins it: the
user rule says a person's explicit start is not refused over a tolerable
condition.
