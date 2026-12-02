# Checks, tools and roles

## Checks (`Lagrange.Engine.Check`)

```elixir
defmodule MyApp.Checks.Heard do
  @behaviour Lagrange.Engine.Check

  @impl true
  def judge(%{id: id, content: content}, _context),
    do: {:passed, %{"heard" => id, "said" => content["said"]}}

  def judge(nil, _context), do: {:not_run, :nothing_heard}
end
```

- `judge(artifact | nil, context)` answers `{:passed, map}`,
  `{:failed, reason}` or `{:not_run, reason}`. Nothing else.
- A check never says where the run goes. The declaration does:
  `blocking`, `send_back: {m, f}`, `hold_at: gate`,
  `refuses_on: {harm, cause}`.
- `judges:` names the artifact type judged, or `:run`. `nil` reaches
  `judge/2` when nothing of that type was produced: answer `:not_run`.
- `Lagrange.Engine.Check.Context` gives the run, the stage (`nil` for a
  precondition), the step, the scope, the recorded artifacts by type and
  this run's earlier verdicts of the same check.
- Optional: `carried/1`, `recorded/1`, `failures/1`, `escalation/2`.

## Tools (`Lagrange.Engine.Tool`)

- A tool is a stage body with no model. Implement `executor_id/0`,
  `version/0`, `timeout/0` and
  `run(consumed, context) :: {:ok, %{atom => term}} | {:failed, atom, term}`.
- `consumed` is the stage's consumed artifacts by type; the answer's keys
  are the types it produces.
- `Lagrange.Engine.Tool.Context` holds ids, the scope and a deadline, never a
  run or stage struct. A tool must not read model-stage state.
- Bump `version/0` when the output for the same input changes; reuse keys
  include it.
- `deterministic?/0` defaults to `true`. Answer `false` when the same
  input may give a different output, or `reuse :by_key` will serve stale
  work.
- Optional: `estimate/2`, `run_scoped/0`, and the MCP half
  `definition/1` and `call/3` for a tool declared `mcp true`.
- Declare it in `tools` and point a stage at it with
  `executor: {:tool, name}`.

## Declared MCP servers (`Lagrange.Engine.McpServer`)

- A product's own MCP server is a module with `name/0` and `spec/1`. A
  stage's role names it under `tools: [servers: [...]]`, beside its grant;
  the build fails on a module without the callbacks, on two servers with one
  name, and on the platform's own server name.
- `spec/1` takes the invocation's context (`:run_id`, `:stage_id`,
  `:workspace`, `:storage_path`) and answers `command`, `args`, `env`,
  `read`, `write`, `network` (`:none` or `{:loopback, port}`), `timeout`
  and `limits` (`stderr_bytes`). The process holds only that: no inherited
  variable, no platform credential, no other path.
- The platform starts it confined for one invocation, speaks JSON-RPC to it
  over stdio, serves it to the model at `/mcp/<token>/<name>` on the egress
  proxy, and stops it when the invocation ends. Both invocation kinds offer
  its tools as `mcp__<name>__<tool>`.
- A tool call that times out or that the server's exit leaves unanswered
  is a tool error the model reads. A host that cannot confine the server
  starts nothing and refuses the step with a sentence; the boot checks warn.

```elixir
defmodule MyApp.Tools.Scene do
  @behaviour Lagrange.Engine.McpServer

  @impl true
  def name, do: "scene"

  @impl true
  def spec(%{workspace: workspace}) do
    %{
      command: Application.app_dir(:my_app, "priv/bin/scene-mcp"),
      args: ["--stdio"],
      env: [{"SCENE_MODE", "draft"}],
      read: [Application.app_dir(:my_app, "priv/scenes")],
      write: [Path.join(workspace, "renders")],
      network: :none,
      timeout: 60_000,
      limits: %{stderr_bytes: 65_536}
    }
  end
end

# in a flow's `model` section
role_options :render, tools: [grants: :run, servers: [MyApp.Tools.Scene]]
```

## Roles (`Lagrange.Engine.Roles.Role`)

- A model role implements `role/0`, `reads/0`, `job/0`,
  `plan(input, context)`, `self_check(plan, input, context)` and
  `execute(plan, input, context)`.
- `plan/2` reads the stage's recorded `input`, never the predecessor's
  output.
- `self_check/3` answers `{:ok, verdict, detail}`; the detail map says why,
  even on a pass.
- `execute/3` runs only after a passing self-check. A failure is
  `{:error, cause, detail}` with a declared cause atom, never free text.
- `use Lagrange.Engine.Roles.Base, role: name` supplies the order the three
  run in.
- `Lagrange.Engine.Roles.Base.planned/5` asks for the plan with launch
  options for the model call, such as `tools:` and `disallowed_tools:` that
  keep a plan call to reading.

## Invariants (`Lagrange.Engine.Invariant`)

- `code/0`, `subjects(scope)`, `check(subject) :: :ok | {:broken, facts}`
  and `repair(subject, facts) :: :ok | :none | {:error, term}`.
- A repair is an ordinary transition through the record's own action,
  never a direct write. Answer `:none` when no safe repair exists.
- List invariants under `lifecycle invariants: [...]`.
