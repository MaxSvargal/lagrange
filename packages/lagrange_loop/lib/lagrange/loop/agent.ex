defmodule Lagrange.Loop.Agent do
  @moduledoc """
  The coder's session, one turn at a time (`coding-loop/FR-007`). The loop
  runs `Lagrange.Loop.Agent.Cli`, the agent CLI in the worktree; a test
  runs a scripted agent in its place.

  A request holds the prompt, the fixed system prompt and settings layer,
  the worktree, the model entry, the session to resume (`nil` for a new
  one), the closing note's schema and `on_call`, a function called with
  the context and the call key (`Lagrange.Loop.Agent.Stream.call/1`) of
  each `assistant` event that answers `:halt` to stop the session at the
  hard limit (`coding-loop/FR-053`). One call streams several events with
  one key; the caller counts each key once (`coding-loop/FR-376`). The
  optional `on_event` is called with every event as it streams
  (`observability/FR-040`).

  The optional `auth_status/1` answers whether the agent is signed in:
  `:ok`, `{:error, reason}` or `:unknown` when it cannot tell
  (`coding-loop/FR-474`). Its options are the agent's, with `:env`, the
  environment of the account it checks (`coding-loop/FR-471`).
  """
  @moduledoc tier: :extension

  @type request :: %{
          optional(:on_event) => (map() -> term()),
          prompt: String.t(),
          system: String.t(),
          settings: String.t(),
          cwd: Path.t(),
          model: keyword(),
          resume: String.t() | nil,
          schema: map(),
          env: [{String.t(), String.t() | false}],
          on_call: (non_neg_integer(), map() -> :cont | :halt)
        }

  @type turn :: %{
          session_id: String.t(),
          text: String.t(),
          note: map() | nil,
          events: [map()],
          wall_ms: non_neg_integer(),
          halted: boolean()
        }

  @doc """
  The options of one turn: `agent_opts`, with `:silent_ms` from the loop's
  `silent_minutes:` unless they set it.
  """
  @spec opts(keyword(), keyword()) :: keyword()
  def opts(agent_opts, config) do
    silent = if m = config[:silent_minutes], do: m * 60_000
    Keyword.put_new(agent_opts, :silent_ms, silent)
  end

  @callback turn(request(), opts :: keyword()) :: {:ok, turn()} | {:error, term()}
  @callback auth_status(opts :: keyword()) :: :ok | {:error, String.t()} | :unknown

  @doc """
  The harness kind this agent is (`model-access/FR-075`): `:claude_cli`,
  `:codex_cli`, `:cursor_cli` or `:api`.
  """
  @callback kind() :: Lagrange.Loop.Agent.Kind.name()

  @doc """
  The kind's declaration of the adapter contract (`model-access/FR-075`,
  `model-access/FR-076`): for each item of the contract
  the mechanism that meets it, or `:none`.
  """
  @callback contract() :: Lagrange.Loop.Agent.Kind.contract()

  @doc """
  A finished turn's token usage per model, or `:not_reported` when the
  harness gave none (`model-access/FR-076`). Never zeros for usage not read.
  """
  @callback usage(events :: [map()]) :: Lagrange.Loop.Agent.Kind.usage()

  @doc """
  The CLI versions the kind's recorded fixtures cover (`coding-loop/FR-184`);
  a provider on another major and minor version is refused.
  """
  @callback versions() :: [String.t()]

  @optional_callbacks auth_status: 1, kind: 0, contract: 0, usage: 1, versions: 0
end
