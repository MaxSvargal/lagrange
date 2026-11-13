## Why

`Gatehouse.PackageSurface.Callers` (`packages/gatehouse/lib/gatehouse/package_surface/callers.ex:1-6`)
is the platform's one compiler call graph (`testing/FR-305`). It reads
`debug_info` and counts remote calls, captures, local calls, `defdelegate`
and macro expansions. It stops short in three ways a product has already
paid for in code of its own. RESHER keeps `tools/gates/beam_calls.ex`
(383 lines) beside it, and `tools/gates/platform_facades.ex` on top, to
get:

- **Ash builder calls.** `Ash.Changeset.for_create(Resource, :post, ...)`
  names an action by an atom. `Callers` sees a call to
  `Ash.Changeset.for_create/3` and nothing about `:post`, so an action
  reached only through a builder looks unused, and a product cannot ask
  which functions reach an action.
- **`{M, :f, args}` references.** Oban workers, jobs and `apply`-style
  tables name a function as a tuple. `Callers` does not read the tuple, so
  the target looks dead (`collect/4` matches only `&M.f/n`, calls and local
  calls).
- **Nodes with arity.** `Callers.read/1` returns `calls: %{mfa =>
  callers_modules}`: the caller is a module, not a function, and there is
  no source line. A rule that names the offending function and line, or
  walks from an entry point, cannot be built on it.

With all three in one graph, a product rule such as "only the facade
modules call `Lagrange.*`" is a few lines of config, not a gate module per
product.

## What Changes

- `Callers.read/1` also counts `Ash.Changeset`, `Ash.Query`,
  `Ash.ActionInput` builder calls that name a literal action as calls to
  that action of a resource, reports a builder it cannot resolve instead
  of guessing, and counts a `{M, :f, args}` tuple of a scanned module as a
  call to the functions it can reach. `Ash.can?/2` and `Ash.can/2` stay
  uncounted.
- `read/1` returns a call graph whose nodes are `{module, name, arity}`
  with the source line of each edge; the existing `modules` and `calls`
  keys keep their shape.
- `package_surface:` takes `facades:` and `routes:`. A module outside the
  facades that calls into a routed namespace fails the surface step,
  naming the file, the line and the facade to use.

## Non-Goals

- Reading `ash_state_machine`, notifier, `Reactor` or code-interface
  action names. Only the builder functions named above are read.
- Replacing `Boundary` (design, Alternatives).
- Moving RESHER's gate. RESHER deletes `platform_facades.ex` when it
  picks this up; that is its own change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1256`, `testing/FR-1257`, `testing/FR-1258`.

## Impact

The app `gatehouse` only: `Gatehouse.PackageSurface.Callers`, the
`package_surface:` settings and the surface step. The three existing
callers of `Callers.read/1` keep working on `modules` and `calls`.

## Consumers

- RESHER: replaces `tools/gates/beam_calls.ex` call reading and
  `tools/gates/platform_facades.ex` with `facades:` and `routes:`.
  Cost: its 90-line facade gate and the call reading in its graph move to
  config; its reachability code keeps its own walk over the new nodes.
  Escape hatch: a product keeps its own gate module and ignores the keys.
- Axonn, Reelsberry: nothing changes without the keys.
