defmodule Lagrange.ModelAccess.Cli.Driver do
  @moduledoc """
  What `Lagrange.Engine.Roles.Model`'s delegated branch needs from a CLI driver.

  A driver produces the harness's own event stream; usage is read out of it
  by `Lagrange.ModelAccess.Cli.Events.extract_usage/1`, the same in a test as in
  a run. A test double fakes launching a process, not the accounting, so
  `invoke/3` returns events, never a usage map.

  `Lagrange.ModelAccess.Cli` is the real implementation and the default
  (`config :lagrange_engine, Lagrange.Engine.Roles.Model, delegated_driver:`
  names another). A harness with no driver gets
  `{:error, {:backend_not_wired, :delegated_cli}}`, and
  `Lagrange.Engine.Roles.Model.Guard` refuses to boot a host with no driver.

  `invoke/3` does not stream: one call, one return, `text` complete. Callers
  that need events as they happen use `opts[:on_event]`.

  A harness that dies mid-stream returns
  `{:error, %Interruption{reason: reason, events: events}}` so
  `Lagrange.ModelAccess.Cli.Invoke` can meter those events. A bare
  `{:error, term()}` is still valid and still metered with no events: a
  spurious gap can be struck, but unrecorded spend cannot be recovered.
  """
  @moduledoc tier: :extension

  alias Lagrange.ModelAccess.Cli.Interruption

  @typedoc """
  One invocation's result.

  `text` is what the agent produced. `events` are
  `Lagrange.Engine.Harness.Event` structs in arrival order: at
  minimum the init line (funding source, model identity) and the terminal line
  (usage, cost, session). Readers interpret fields through
  `Lagrange.Engine.Roles.Model.Harness.Wire`.

  A driver missing one of those lines passes on what it has; metering then
  records `:unmeterable` rather than a zero.
  """
  @type invocation :: %{
          required(:text) => String.t(),
          required(:events) => [Lagrange.Engine.Harness.Event.t()]
        }

  @typedoc """
  Where one invocation runs.

  `storage_path` is the run's own directory: the agent home, the raw stream,
  everything the child may write. `cwd` is where the child starts; `nil` means
  no workspace (e.g. a design variant generated for a tenant, not a project).

  Both are derived by the caller, which owns whether a run is fit to start;
  the driver only launches a child process.
  """
  @type paths :: %{
          required(:storage_path) => String.t(),
          required(:cwd) => String.t() | nil
        }

  @doc """
  Runs one interaction through the locally installed agent CLI.

  `paths` says where it runs (`t:paths/0`). Attribution never reaches the
  driver; the caller meters.

  A failure after launch returns `{:error, %Interruption{}}` with the events
  collected so far, so the consumption can still be metered.
  """
  @callback invoke(prompt :: String.t() | [map()], paths :: paths(), opts :: keyword()) ::
              {:ok, invocation()} | {:error, Interruption.t()} | {:error, term()}

  @doc """
  Whether a bare `{:error, reason}` from `invoke/3` means nothing was launched.

  Optional; without it every interrupted invocation gets an
  `Lagrange.Metering.AccountingGap`, since an over-recorded gap is correctable
  and unrecorded spend is not. Answering `true` suppresses the gap, so answer
  it only for reasons produced before a child starts.
  """
  @callback pre_launch_refusal?(reason :: term()) :: boolean()

  @doc """
  Whether a launch begun now could authenticate, read from the host alone.

  Optional; without it a driver is assumed able. The stage worker asks before
  it claims a slot, so a host with no credential holds an admitted run
  (`model-access/FR-038`) and does not start it only to fail it.
  """
  @callback availability() :: Lagrange.ModelAccess.Backend.Availability.t()

  @doc """
  `availability/0` for one harness kind, `:claude_cli` or `:codex_cli`, which
  `Lagrange.ModelAccess.Cli.Invoke.invoke_metered/5` asks before choosing a
  tier's fallback. Optional; without it `availability/0` answers for both.
  """
  @callback availability(kind :: atom()) :: Lagrange.ModelAccess.Backend.Availability.t()

  @optional_callbacks pre_launch_refusal?: 1, availability: 0, availability: 1
end
