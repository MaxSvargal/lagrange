# Engine ports

`Lagrange.ModelAccess.EngineHarness` implements `Lagrange.Engine.Harness` and
`Lagrange.ModelAccess.EngineModels` implements `Lagrange.Engine.Models`. The
engine reaches a model only through them.

## Two backend kinds

- `:delegated_cli`: `Lagrange.ModelAccess.Cli` launches the agent CLI, and the
  harness runs the tool loop (`Backend.loop(:delegated_cli) == :harness`).
- `:api`: `Lagrange.ModelAccess.Api` runs the tool loop itself over the
  provider's Messages API (`Backend.loop(:api) == :platform`). Its file,
  search and shell tools run as confined commands, and the engine's tools
  run in-process. It writes the harness's event shapes, so readers and the
  engine see one stream.
- A tier binds the kind (`Lagrange.ModelAccess.Tier`'s `backend`, default
  `:delegated_cli`). Nothing else picks it; never pass a driver by kind
  yourself.
- An organization's own key always runs on `:api`. A CLI child never holds
  an API key: `ANTHROPIC_API_KEY` is dropped from its environment.

## Two harness kinds

- `Lagrange.ModelAccess.Cli` launches either CLI. The catalog's `kind`
  picks it per launch: `:claude_cli` (the Claude CLI) for an `:anthropic`
  model, `:codex_cli` (`codex exec`, `Lagrange.ModelAccess.Cli.Codex`) for
  an `:openai` one. Codex lines are read into the Claude CLI's event shapes;
  readers and metering see one stream.
- A `:codex_cli` launch runs on the host's ChatGPT sign-in: the file
  `CODEX_AUTH_FILE` names, copied into each launch's `CODEX_HOME` and written
  back when the CLI refreshed it (`Lagrange.ModelAccess.Cli.CodexAuth`).
  Unset or unreadable, the kind answers `availability/0` with
  `:unauthenticated` and `:openai` counts as not configured. The child's
  environment drops `OPENAI_API_KEY` and every Claude credential, and gets
  its own `CODEX_HOME` inside the agent home.
- A tier may name a fallback binding on the other kind; it serves when the
  tier's kind is unavailable, or refuses for `:quota` or `:rate_limit`
  before its first tool call (`Lagrange.ModelAccess.Cli.Fallback`):

  ```elixir
  config :lagrange_model_access, Lagrange.ModelAccess.Cli.Args,
    fallbacks: [balanced: [provider: :openai, model: "gpt-6-sol", effort: "medium"]]
  ```

  A fallback on the tier's own kind is refused (`{:fallback_same_kind, kind}`),
  and a fallback carries no fallback of its own. `opts[:fallback]` on
  `Cli.Invoke.invoke_metered/5` overrides the tier's. The invocation records
  `:kind_asked`, `:kind_served` and `:fallback_reason`.

## Bind the drivers

```elixir
config :lagrange_engine, Lagrange.Engine.Roles.Model,
  operator_credential_env: ["CLAUDE_CODE_OAUTH_TOKEN"]

config :lagrange_model_access, Lagrange.ModelAccess.Api,
  api_key: System.get_env("ANTHROPIC_API_KEY")
```

- `Lagrange.ModelAccess.Cli` is the default driver. A host with no driver
  answers `{:refused, :no_driver}` and `Lagrange.Engine.Roles.Model.Guard`
  refuses to boot it.
- A launch on an `:api` tier with no key answers
  `{:refused, %Availability{backend: :api, reason: :unauthenticated}}`
  before anything starts.
- Set each credential in the environment, never in config literals or on
  a command line.
- In tests, stub the provider with `Req.Test` under
  `Lagrange.ModelAccess.Api`'s `req_options: [plug: {Req.Test, Lagrange.ModelAccess.Api}]`.

## Write a test double as a driver

A double fakes launching a process, not the accounting. It returns the
harness's events; metering reads usage out of them.

```elixir
defmodule MyApp.FakeDriver do
  @behaviour Lagrange.ModelAccess.Cli.Driver

  @impl true
  def invoke(_prompt, _paths, _opts), do: {:ok, %{text: "done", events: []}}
end
```

- Never return a usage map from `invoke/3`. A double with no terminal event
  is metered as `:unmeterable`, not as zero.
- Return `{:error, %Lagrange.ModelAccess.Cli.Interruption{reason: reason,
  events: events}}` for a child that died mid-stream, so its events are
  metered.
- Implement `pre_launch_refusal?/1` only for reasons produced before a child
  starts. Answering `true` suppresses the accounting gap.
- Implement `availability/0` to report a missing credential before a slot is
  claimed. Build its value with `Lagrange.ModelAccess.Backend.available/1` or
  `Lagrange.ModelAccess.Backend.unavailable/3`.

## Launch through `Cli.Invoke`, never through the driver alone

```elixir
alias Lagrange.ModelAccess.Cli.Invoke

Invoke.invoke_metered(
  Invoke.driver(),
  prompt,
  %{storage_path: storage_path, cwd: workspace},
  [],
  attribution
)
```

- `invoke_metered/5` is the one place that launches and meters. A direct
  `driver.invoke/3` call is unmetered spend.
- It answers `{:ok, invocation}`, `{:interrupted, reason, events}`,
  `{:error, reason}` or `{:refused, reason}`. Treat `:refused` as "nothing
  launched".
- The caller derives the paths. `Lagrange.ModelAccess.Cli.invoke/3` refuses a
  `:storage_path` or `:cd` option, and answers a message-list prompt with
  `{:error, {:unsupported_prompt_shape, :message_list}}`: pass one string.
- Use `opts[:on_event]` to see events as they arrive. It must not
  accumulate usage, and `invoke/3` still returns once.
- Two launches into one `storage_path` at once get
  `{:error, {:agent_home_busy, path}}`; give each invocation its own.

## Replays never reach the network

`EngineHarness.offline_driver/0` is `Lagrange.ModelAccess.EngineHarness.Offline`,
which raises on every launch. A replay that reaches it has incomplete
recordings; record them, do not swap in the real driver.
