defmodule Lagrange.Engine.Workers.RawCaptureSweepWorker do
  @moduledoc """
  Removes a run's kept raw stream once it is older than the retention window.

  The work list comes from the database (`Lagrange.Engine.Run`'s
  `:with_expired_capture`), never from a directory walk: a walk finds only this
  node's disk, and a node that never swept could not enumerate what it owes. One
  row's failure is the next pass's problem, not the batch's.

  The file goes; the run's decision does not. `capture_raw_stream?` stays `true`
  on the swept row, because it records what was chosen, not whether the file is
  still there. An expired run therefore stays on the work list, which costs one
  `{:error, :enoent}` per pass.

  Seven days by default, overridable per deployment, never per caller: long
  enough to look into last week's run, short enough that a verbatim copy of the
  conversation is not kept indefinitely.

  Executor recordings older than the window go too (`agents/FR-422`), except
  those of a `record` replay's runs, which a golden set version names.
  """
  @moduledoc tier: :public
  use Oban.Worker, queue: :stages, max_attempts: 3

  import Ecto.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Artifact
  alias Lagrange.Engine.Evals.Replay
  alias Lagrange.Engine.Evals.ReplayPair
  alias Lagrange.Engine.Roles.Model.Delegated.RawStream
  alias Lagrange.Engine.Workspace

  require Logger

  @default_retention_days 7

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    days = args["retention_days"] || retention_days()

    # ⚠️ Pinned once for the whole pass, so every row is judged against one bound.
    cutoff = captured_before(days)

    case Engine.list_runs_with_expired_capture(cutoff, authorize?: false) do
      {:ok, runs} ->
        swept = runs |> Enum.map(&sweep/1) |> Enum.count(& &1)
        recordings = sweep_recordings(cutoff)

        :telemetry.execute(
          [:lagrange, :engine, :raw_capture, :swept],
          %{count: swept, recordings: recordings},
          %{cutoff: cutoff, retention_days: days}
        )

        :ok

      {:error, error} ->
        {:error, error}
    end
  end

  @doc "The configured retention window, in days."
  @spec retention_days() :: pos_integer()
  def retention_days do
    Lagrange.Config.get_env(:lagrange_engine, __MODULE__, [])[:retention_days] ||
      @default_retention_days
  end

  @doc """
  The cutoff one pass judges every run against. Exposed so a test can name the
  boundary rather than wait for it.
  """
  @spec captured_before(pos_integer(), DateTime.t()) :: DateTime.t()
  def captured_before(days \\ nil, now \\ Lagrange.Engine.Clock.now()) do
    DateTime.add(now, -(days || retention_days()) * 24 * 60 * 60, :second)
  end

  @doc "Removes executor recordings kept before `cutoff` that no `record` replay names."
  @spec sweep_recordings(DateTime.t()) :: non_neg_integer()
  def sweep_recordings(cutoff) do
    golden =
      from(pair in ReplayPair,
        join: replay in Replay,
        on: replay.id == pair.replay_id,
        where:
          replay.mode == :record and
            (pair.run_a_id == parent_as(:recording).run_id or
               pair.run_b_id == parent_as(:recording).run_id)
      )

    {count, _rows} =
      from(recording in Artifact,
        as: :recording,
        where:
          recording.type == :executor_recording and recording.inserted_at < ^cutoff and
            not exists(golden)
      )
      |> Lagrange.Resource.repo().delete_all()

    count
  end

  # `agents/FR-264`: a run's records are the `streams/` directory, one file per
  # invocation, and, for a run kept before records were divided, the single
  # legacy file. Both go.
  #
  # ⚠️ Answers only whether this pass removed something: a record already gone,
  # or a run with no derivable path, is not a failure worth a log line.
  defp sweep(run) do
    case Workspace.run_path(%{tenant_ref: run.tenant_id, run_ref: run.id}) do
      {:ok, run_path} ->
        streams = remove_streams(run, RawStream.streams_dir(run_path))
        legacy = remove_legacy(run, RawStream.legacy_path(run_path))
        streams or legacy

      {:error, _no_path} ->
        false
    end
  end

  defp remove_streams(run, dir) do
    if Workspace.exists?(dir) do
      case Workspace.rm_rf(dir) do
        {:ok, _removed} ->
          true

        {:error, reason, path} ->
          kept(run, {reason, path})
          false
      end
    else
      false
    end
  end

  defp remove_legacy(run, file) do
    case Workspace.rm(file) do
      :ok ->
        true

      {:error, :enoent} ->
        false

      {:error, reason} ->
        kept(run, reason)
        false
    end
  end

  # Left where it is and found again next pass, which is the whole reason one
  # row's failure does not end the batch.
  defp kept(run, reason) do
    Logger.warning(
      "agents: the raw record for run #{run.id} could not be removed " <>
        "(#{inspect(reason)}); it stays until the next sweep"
    )
  end
end
