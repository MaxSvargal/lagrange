## Why

A product whose agent drives its own tool (a renderer, a modeller, a domain
service) has no way to give a stage that tool. `Cli.Args` passes any
`mcpServers` map, but no role option declares one, and `Cli.Invoke.with_tool_grant`
replaces the map with the grant's whenever the stage holds a tool grant. A tool
written by a product should not run with the model child's reach either. It may
hold a licence, a heavy binary or a port the agent must not touch.

The first consumer is Reelsberry, whose previz step has an agent drive Blender
through an MCP server. Its slice D waits on this.

Depends on: none.

## What Changes

- A new role option under the `tools` concern lists MCP server modules for a
  stage. Each module implements one behaviour that says how to start the server
  and what it may reach.
- The platform starts each declared server as its own stdio process, under its
  own confinement, for the length of the invocation. The model reaches it on the
  egress proxy, beside the grant, the way it reaches the grant today.
- The model's MCP config holds the grant and the declared servers together. A
  grant no longer overwrites anything, and a stage with no grant can still hold
  a server.
- `:api` and `:delegated_cli` offer the same declared tools, because both call
  the same platform route.
- A host that cannot enforce the confinement never starts the server. The stage
  ends as unavailable with a sentence a person can read, and the release still
  starts, with a boot warning.
- The test kit ships a fake server that answers from a script over real stdio.

## Non-Goals

- A catalogue of servers, a registry of tool names or a tenant-level choice of
  servers. A stage names modules.
- Remote MCP servers over HTTP. The bridge reaches a local stdio process only.
- Metering what a server's tool costs. A product that charges for it reserves
  in its own code.
- Server-initiated requests such as sampling or elicitation. The bridge forwards
  requests the model makes and the replies to them.
- Sharing one server process across stages or runs.
- Renaming the platform's own MCP server, which another change owns.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `model-access`: adds `model-access/FR-073` (a stage declares external MCP
  servers beside its grant) and `model-access/FR-074` (a declared server runs
  confined, over stdio, and ends with its invocation). Modifies
  `model-access/FR-027`, whose sentence on the MCP grant now names declared
  servers.

## Consumers

one (incubating)

Principle XIII.1 would keep this in the product until a second consumer. It
cannot stay there, because the model's launch config, the egress proxy and the
child's confinement are internals of `lagrange_model_access` that no product
reaches. The cost stays small for that reason.

Cost: one role option, one behaviour with two callbacks, one route on the existing proxy.
Escape hatch: a product leaves the option out and nothing starts, or it offers its tool through an engine tool grant in-process.

## Impact

- `Lagrange.ModelAccess.Cli.Invoke`, `Cli.Grants`, `Cli.Egress` and the `:api`
  backend's tool loop.
- `Lagrange.Engine.RoleOptions` and `ops/baselines/role_options.ceiling`, which
  grows by one (`engine/FR-472`).
- `Lagrange.Engine.Manifest`, which must stop reading a declared server as a
  platform tool.
- No migration and no Ash resource.
