# State guards

A state machine's `transition_state/1` checks the state Ash loaded, not
the row at write time. Two writers that both loaded `:queued` both pass.
`Lagrange.Resource.Changes.RequireState` puts the state into the `UPDATE`'s
own filter, so the second writer fails instead of overwriting the first.

## Guard a transition

```elixir
update :start do
  require_atomic?(false)
  change(transition_state(:capturing))
  change({Lagrange.Resource.Changes.RequireState, state: :queued})
end
```

- `state:` is an atom or a non-empty list of atoms, for a transition that
  may leave several states.
- Keep `require_atomic?(false)`. The atomic path puts the guard in a
  subquery that `READ COMMITTED` does not re-check after a row lock;
  `RequireState` refuses to run atomically for that reason.
- It filters the state machine's state attribute, or `:state` on a
  resource without `AshStateMachine`.

## The loser of a race

The second writer gets `Ash.Error.Changes.StaleRecord`. Handle it as a
refused transition: tell the person the record moved on, or, in an
AshOban worker, cancel the job. Never retry it blindly.

## The `StateGuard` verifier

On a resource that adopts `Lagrange.Resource`, the build fails when a
guarded action's `state:` disagrees with its transitions:

- The guard's states must equal the union of the `from:` states of the
  transitions for that action, compared as sets. `from: :*` is expanded
  to every state.
- A transition with no guard compiles; a guard with no transition
  compiles. Transitions declared with `action: :*` are not counted.
- When a transition gains a `from:` state, change the guard with it.
