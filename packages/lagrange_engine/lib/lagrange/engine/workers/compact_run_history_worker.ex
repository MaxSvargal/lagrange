defmodule Lagrange.Engine.Workers.CompactRunHistoryWorker do
  @moduledoc """
  Archives and compacts finished runs whose thread has been idle past the
  window (`agents/FR-431`), through `Lagrange.Engine.RunArchive`.

  A no-op unless `enabled?`. One run's failure leaves that run hot for the
  next pass, and the pass goes on.
  """
  @moduledoc tier: :public
  use Oban.Worker, queue: :stages, max_attempts: 3

  alias Lagrange.Engine
  alias Lagrange.Engine.RunArchive

  require Logger

  @default_idle_days 30

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    if args["enabled?"] || config()[:enabled?] do
      compact(idle_since(args["idle_days"]))
    else
      :ok
    end
  end

  @doc "The configured idle window, in days."
  @spec idle_days() :: pos_integer()
  def idle_days, do: config()[:idle_days] || @default_idle_days

  @doc "The cutoff one pass judges every thread against."
  @spec idle_since(pos_integer() | nil, DateTime.t()) :: DateTime.t()
  def idle_since(days \\ nil, now \\ Lagrange.Engine.Clock.now()) do
    DateTime.add(now, -(days || idle_days()) * 24 * 60 * 60, :second)
  end

  defp compact(cutoff) do
    case Engine.list_compactable_runs(cutoff, authorize?: false) do
      {:ok, runs} ->
        archived = Enum.flat_map(runs, &compact_run/1)
        compacted = length(archived)
        events = Enum.sum(archived)

        :telemetry.execute(
          [:lagrange, :engine, :run_history, :compacted],
          %{count: compacted, events: events},
          %{idle_since: cutoff}
        )

        Logger.info("run history compaction pass: #{compacted} runs archived, #{events} events")

        :ok

      {:error, error} ->
        {:error, error}
    end
  end

  defp compact_run(run) do
    case RunArchive.compact(run) do
      {:ok, compacted} ->
        [compacted.__metadata__.events_archived]

      {:error, reason} ->
        Logger.warning("run #{run.id} left uncompacted: #{inspect(reason)}")
        []
    end
  end

  defp config, do: Lagrange.Config.get_env(:lagrange_engine, __MODULE__, [])
end
