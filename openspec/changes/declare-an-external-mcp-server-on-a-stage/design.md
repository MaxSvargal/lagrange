## Context

`Cli.Args.mcp_config/1` encodes whatever `:mcp_config` holds, and passes
`--strict-mcp-config`. `Cli.Invoke.with_tool_grant/2` calls
`Keyword.put(:mcp_config, Grants.mcp_config(token))` and then `Egress.confine/1`,
so a grant replaces the map. The grant is an HTTP MCP server at
`http://127.0.0.1:<port>/mcp/<token>` on the egress proxy. `Egress.confine/2`
narrows the child's network to that proxy and refuses a launch with no proxy.
`Cli.Launch.confine/2` uses `ExSandbox.Hardening.Confinement.confine` (bwrap or
`sandbox-exec`) and raises `cannot_enforce`. `Engine.Manifest.platform_tools/1`
reads `mcpServers` keys as platform tools and adds the hard-coded server name.
No living requirement mentions a stage-level server.

## Goals / Non-Goals

**Goals:** a stage holds a product's MCP server without losing its grant. The
server runs with less reach than the agent, and the agent cannot reach what the
server reaches. Both invocation kinds behave the same.

**Non-Goals:** see `proposal.md`.

## Decisions

- **The platform owns the process and bridges it over the existing proxy.** The
  model's config names an HTTP server on the egress proxy,
  `/mcp/<token>/<server>`, and the proxy forwards each JSON-RPC request to the
  server's stdin and returns the reply with the same id. Alternative: name a
  `stdio` command in `mcpServers` and let the CLI start it. Rejected for four
  reasons. The child inherits the CLI's confinement and file view, so the agent
  would hold whatever the server holds, which is the thing to prevent. Nesting a
  second `bwrap` inside the first needs user namespaces a hardened host denies,
  and `sandbox-exec` does not nest. The `:api` backend has no CLI to start it,
  which breaks `model-access/FR-050`. And the platform would have no hand on the
  process for kill, limits or stderr.
- **Behaviour module, not data.** A server is a module with `name/0` and
  `spec/1`. `spec/1` takes the invocation context and returns
  `%{command, args, env, read, write, network, timeout, limits}`, where `network`
  is `:none` or `{:loopback, port}`. Project rule: a package takes behaviour as
  modules, never rules held as data. Alternative: a keyword list in the role
  option. Rejected. It cannot compute a per-run work directory.
- **One entry per server, not aggregation into the platform's server.** Tool
  names are the product's and stay stable (`mcp__scene__render`) whatever the
  platform's server is called. Aggregating would tie them to a name another
  change is renaming, and would hide the grant-free case.
- **Server tools are not filtered by the profile.** A stage declares a server to
  use it. `model-access/FR-027` narrows platform tools because a run's grant holds
  more than one role should see. A declared server has no such gap. Add an
  allowlist when a product needs one.
- **`with_tool_grant` stops being the only writer.** `Invoke` computes the config
  once as the grant's entry merged with the declared servers' entries, and
  confines whenever the merged map is non-empty. The `:mcp_config` caller option
  stops being read from outside (`model-access/FR-027/S3`), so nothing bypasses
  the declaration.
- **A host that cannot confine is a stage outcome, not a boot refusal.** Running
  unconfined would break isolation, so it never happens. Refusing to boot would
  take the whole product down for one step, so the user's experience rule
  selects a warning at boot and an unavailable step at run time. Boot checks
  already carry `{:warn, message}`, and `mix lagrange.doctor` prints them.
- **The start is lazy per invocation.** The server starts before the model's first
  turn, so a server that fails to start ends the stage as unavailable without a
  model charge.
- **One assumption.** `tools/list` is answered once and cached for the invocation.
  A server that changes its tools mid-run is not supported.

## Reuse record

- `Cli.Grants` token and route on the egress proxy: reused. A server route is a
  child of the token, and revoking the token closes it.
- `Cli.Egress.confine/2`: reused for the model child, unchanged.
- `ExSandbox.Hardening.Confinement`: reused for the server process.
- `LagrangeBrowser.BrowserSandbox`: read as the nearest long-lived sandbox.
  Not reused, because it manages an image and a Beam mechanism a stdio server has
  no need for. Its `open`, `exec`, `close` shape informs the owner process.
- `Engine.RoleOptions`: reused as the place the option lives, under `tools`.
- Test kit's scripted model (`engine/FR-446`): reused to drive tool calls.
- Principle XIII.5 and ADR 0012 rule 2: no new DSL entity, because a role option
  with a module list is the thinnest declaration that works.

## Enforcement

`mcp_config/1` has one writer, and the proxy route refuses a token whose stage
did not declare the server. The role option's build-time check enforces the
module and name rules. The ceiling test enforces the count (`engine/FR-472`),
read from `ops/baselines/role_options.ceiling`, which this change raises from 13 to 14.
Scenarios `model-access/FR-073/S1-S4`, `FR-074/S1-S5` and `FR-027/S3` are graded
by contract tests using the fake server, the scripted model and a fake
confinement mechanism.

## Risks / Trade-offs

- [The bridge adds a hop per tool call] → It is one local HTTP request and one
  pipe write. A renderer's tool call takes seconds.
- [A long tool call passes the CLI's MCP timeout] → `timeout` from `spec/1` is set
  on the config entry, as the grant does with `@tool_timeout`.
- [The server's stdout carries a non-JSON line] → The bridge counts it as a
  protocol error, returns a tool error and keeps the line in the stderr record.
- [The real sandbox differs from the fake] → A host test under `requires` covers
  no-network and no-credential on a host with bwrap, beside the fake's scenarios.
