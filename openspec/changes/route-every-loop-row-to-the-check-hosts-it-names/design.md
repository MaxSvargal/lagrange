## Context

See proposal.md, Why. `describe-the-host-fleet-in-one-file` (`deployment/FR-478`) derives every route of a host from one file; `route-a-loop-host-to-its-own-seats-first` (`deployment/FR-2201`) added dual rows and an optional `checks`. This change makes the route explicit and adds the owner's refusals.

## Decisions

- **D1. `checks` is required on a loop row, not defaulted.** A default from the product match is what sent 217's runs to dev1. A refusal at read names the row and the line to add, which costs one line per loop row and removes the class of fault. A dual row names itself in its own `checks` to keep its own seats first.
- **D2. `forbidden` is one fleet-level map, keyed by product.** The owner states rules as "host X is not a host of project P". One table states each rule once, a reviewer reads it in one place, and the refusal names the product it protects. Entries match a row's `name` or its `ssh`, so the guard holds even when a row is renamed.
- **D3. The guard runs on derived values, not on the file's shape.** Forwards, forward targets, authorized lines and seats are all derived; checking the derived values of every host catches a forbidden host however it would be reached (a chain successor, a forwarder, a router). The read-time check on `checks` gives the earlier, clearer message for the common case.
- **D4. `Route` is pure and built once.** `Route.build(fleet)` returns `%{seats: %{name => [row]}, clients: %{name => [{row, :router | :forwarder}]}, chains: %{product => [row]}}`; `derive/2` reads it. Today `prefix/3` and `forwarders/3` call `seats_of/2` per row per client, so derive is quadratic in rows and each reader repeats the filter; one map removes both. The refactor is a separate task whose oracle is the existing derive tests, unchanged.

## Risks / Trade-offs

- [Every host repository must add `checks` before its next converge] -> the refusal names each row; the orchestrator adds the lines in the same step it lands this (task 3.2).
- [A forbidden entry naming a row that holds the product refuses converge of every host] -> intended: such a fleet is wrong until the row drops the product.

## Forward review

### Related changes

- `route-a-loop-host-to-its-own-seats-first`: narrowed; `checks` becomes required for a loop row.
- `declare-the-git-primary-and-guard-its-forward-targets`: extended; a forbidden host is refused as a forward target as a hand forward is.

### Options

Two-way door: removing `forbidden` and the required check restores the product match.

### Load and time budget

Derive becomes one pass building `Route`, then a lookup per host; no new I/O.

### Complexity

One new module of pure functions; three filters in `Fleet` become map reads.

### Resource bounds

None new: `Route` holds one entry per row and product, the size of the fleet file.

### Recursion and re-entry

None: `Route.build/1` is a pure function of the fleet; derive calls it once.

### Failure and degraded mode

A refused read or derive stops the converge before any task runs, naming the row and the fix; hosts keep their last converged values until the fleet is fixed.

### Security and tenancy

Tightens: no key of a loop host is authorized on a check host it does not name, and no forbidden host receives a product's mirror or runs.

### Public interface

Fleet row `checks` becomes required on a loop row; new fleet key `forbidden`; new module `LagrangeHost.Fleet.Route` (internal). `mix host.fleet add --role loop` takes `--checks`. Incompatible for a fleet file whose loop rows omit `checks`; the refusal names the line.

### Observability

Each refusal names the product, host and derived key; `/etc/lagrange/mix.env` shows the routes.

### Second and third step

A `mix host.fleet check` that reads every host repository's fleet file and reports the rows each would refuse, before a converge.
