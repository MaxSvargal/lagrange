# SCR-001: task 1.2 says "over `Lagrange.Engine.Mcp`", which answers only a granted token over HTTP and lives in a package the loop does not depend on

Status: accepted

Recommended: accept the server as built, `Lagrange.Loop.Mcp` in `lagrange_loop`, which keeps the engine's conventions (a tool's failure is an `isError` result, never a JSON-RPC error; `-32601` for an unknown method) on standard input and output; change the task's "over `Lagrange.Engine.Mcp`" to "with `Lagrange.Engine.Mcp`'s conventions" and the design's reuse record to match.

## Trigger

Signature: contradiction
Criterion: task 1.2, design "Reuse record"
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> - [ ] 1.2 Add `mix lagrange.loop mcp` over `Lagrange.Engine.Mcp`, ...

> - `Lagrange.Engine.Mcp`, the MCP protocol as one pure function, for
>   `mix lagrange.loop mcp`; the loop's tools are declared as engine tools.

## Why the loop cannot satisfy it

`Lagrange.Engine.Mcp.handle/4` takes an HTTP method, a bearer token and a
body. It answers only a token found in `Lagrange.Engine.Grants`, and lists
only the tools a run's pipeline declares `mcp true` or a configured scope
answers. A chat starts `mix lagrange.loop mcp` as a stdio server: there is
no HTTP request, no token and no grant, and the loop's commands are not
engine tools. `lagrange_loop` depends on `lagrange_resource` only; adding
`lagrange_engine` would pull the engine's application and repository into
every loop command for one protocol helper. Building "over" it would mean
minting a grant per chat and declaring each loop command as an engine tool,
which the spec does not ask for and no scenario reads.

## Fault layer

Design/tasks

`coding-loop/FR-009` names the command, its tools and the presence row,
not the engine module. The fault is in the reuse record and the task's
wording.

## Proposed replacement

> - [ ] 1.2 Add `mix lagrange.loop mcp`, a stdio server with
>   `Lagrange.Engine.Mcp`'s conventions, ...

> - `Lagrange.Engine.Mcp`'s conventions for `mix lagrange.loop mcp`: a
>   tool's failure is an `isError` result, never a JSON-RPC error. The
>   server is `Lagrange.Loop.Mcp`, one tool per command.

## Behavior change?

**NO**

The scenarios `coding-loop/FR-009/S1` to `S3` hold as written; only the
module the server is built on differs.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [x] tasks.md (task 1.2 wording)
- [x] design.md (reuse record)

## Alternatives considered

- Add `lagrange_engine` as a loop dependency and route stdio lines
  through `handle/4` with a minted grant. Rejected: it starts the engine
  for every loop command and adds a grant no scenario reads.
- Move the protocol core out of `Lagrange.Engine.Mcp` into a shared
  package both use. Possible later; it changes the engine, which this
  change does not touch.

## Decision

By: person (MaxSvargal, standing permission 13)
Date: 2026-11-16
Rationale: the loop runs as a stdio server with no HTTP request or grant; pulling the engine into every loop command for one protocol helper costs more than it reuses. Behavior and scenarios are unchanged; a shared protocol package stays possible later.
