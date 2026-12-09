## Context

See proposal.md, Why. The shim is the mix of every account of a loop host (`deployment/FR-1676`); it must start fast, never compile, and work when the repository's own build is broken. That rules out running the router inside the repository's Mix project.

## Decisions

- **D1. Facts in, placement out.** The shim gathers only what it must read from the host (env, `/proc/stat` twice, `df`, slot files, cached build directories, the check hosts' exits) and passes them as one JSON object. `MixRoute.decide/1` is pure, so every rule gets a table test and a property test (no placement for a read-only task needs a slot; no placement admits here at or over the ceiling) without stand-in commands.
- **D2. An escript installed by the role, not a release.** The escript carries its own compiled code and needs only the host's Erlang, which every loop host has for its toolchain. The role builds it from the pinned `lagrange_host` checkout during converge, so it never depends on the work tree the run is for.
- **D3. Asking the hosts stays in the shim, in a loop.** A seat's answer can be "busy" now and free in 15 s; the shim calls the router again with the new answers each poll, so the router never sleeps or does I/O.
- **D4. A missing or failing router is a named refusal.** With no router the shim exits 75 naming the binary and the converge that installs it; it never runs a command here unguarded. This is a converge fault, visible at once, and the health pass's existing failed-units findings carry it.

## Risks / Trade-offs

- [Escript start adds about 0.2 s to each mix call] -> measured in task 1.3; a mix run that goes to a seat costs seconds, and read-only commands are classified by the shim's first `case` before the router (they need no facts).
- [Two languages to read for one behaviour] -> the shim shrinks to fact gathering and transport, each a few named functions.

## Forward review

### Related changes

- `keep-loop-vms-out-of-the-fallback-slots`: depended on; its rules are among those the router decides.
- `admit-a-fallback-run-under-a-cpu-ceiling`, `send-a-mix-run-in-its-callers-seat-class`: their rules move unchanged.

### Options

Two-way door: the shim's previous version stays in git; reverting the role task and the shim restores it.

### Load and time budget

One escript start per mix run and per poll while waiting (every 15 s); target under 300 ms at p95 on 217.

### Complexity

`decide/1` is a fixed sequence of checks over the facts, linear in the number of check hosts and slots.

### Resource bounds

The facts are bounded by the host list, the slot count and the cached builds of one repository (the newest four).

### Recursion and re-entry

The router starts no mix; the placement the shim executes carries `GATEHOUSE_LOCAL_ONLY=1` as today, so a run never routes itself twice.

### Failure and degraded mode

No router or a router error: the shim exits 75 naming it (D4). A malformed fact (an unreadable `/proc/stat`) is a placement `wait` naming the fact, as the shim's own unread cases are today.

### Security and tenancy

No new account, key or network path; the escript runs as the calling account and reads stdin only.

### Public interface

New internal module `LagrangeHost.MixRoute` and the installed binary `lagrange-mix-route`; the shim's command line and env are unchanged.

### Observability

The router returns the line the shim says; with `LAGRANGE_MIX_TRACE=1` the shim writes the facts and the placement to stderr.

### Second and third step

The health collector's builds and seats probes reading the same facts through the router's JSON shape.
