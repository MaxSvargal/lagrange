defmodule Lagrange.Engine.Walls do
  @moduledoc """
  The walls a run hits (`agents/FR-291`): the code table, and `record/1`, the only writer.

  Codes are stable. A code is never renamed or reused, and a new condition
  gets a new code. Every code here is of kind `:progress`; a rule another
  change defines records `:invariant` walls through the same writer, with
  codes of its own.

  ## Recording never fails the run

  `record/1` rescues and logs every failure and always answers `:ok`:
  a wall is a signal about the run, and a run stopped by its own
  observation would be the worst wall of all.

  ⚠️ Written as the platform (`authorize?: false`): the engine records by
  rule, with `run_id` from its own records, never from input.
  """

  require Ash.Query
  require Logger

  alias Lagrange.Engine.RunWall

  @codes %{
    verification_exhausted: "the run ended because the verifier's attempts ran out",
    continuations_exhausted: "the run ended because a stage's continuations ran out",
    stage_timed_out:
      "the run ended because a stage was silent past its deadline or ran past its ceiling",
    repeated_tool_call:
      "within one stage, the same tool was called with identical input three times in a row",
    edit_drought:
      "within one coder stage, 25 tool calls in a row changed no file through a file-writing tool",
    reply_reasked: "a role's reply could not be read, and the role was asked again",
    same_verifier_failure:
      "two verifier attempts in a row of one run failed on the same set of failures",
    tool_refused: "the harness refused a tool the role tried to use",
    scaffold_broken:
      "a scaffold recipe passed its check, and building it raised or the application did not compile",
    stopped_by_person: "the person stopped the run",
    decision_expired: "a decision waited on the person until it expired",
    directive_mid_run: "the person sent the run a directive while it was working",
    rerun_after_end:
      "the person started a new run in the same conversation within ten minutes of the " <>
        "previous run's ending"
  }

  @doc "The `:progress` codes and what each means."
  @spec codes() :: %{atom() => String.t()}
  def codes, do: @codes

  @doc "Whether `code` is one of this table's codes."
  @spec code?(atom()) :: boolean()
  def code?(code), do: Map.has_key?(@codes, code)

  @typedoc "One wall to record."
  @type wall :: %{
          required(:run_id) => Ecto.UUID.t(),
          required(:code) => atom(),
          optional(:stage_id) => Ecto.UUID.t() | nil,
          optional(:detail) => map(),
          optional(:count) => pos_integer(),
          optional(:kind) => :progress | :invariant | :verification,
          optional(:repaired_at) => DateTime.t() | nil
        }

  @doc """
  Records `wall`, or counts it again when its run, stage and code already
  have one. Never raises; always `:ok`.
  """
  @spec record(wall()) :: :ok
  def record(%{run_id: run_id, code: code} = wall) when is_binary(run_id) and is_atom(code) do
    attrs = %{
      run_id: run_id,
      stage_id: Map.get(wall, :stage_id),
      code: code,
      kind: Map.get(wall, :kind, :progress),
      repaired_at: Map.get(wall, :repaired_at),
      detail:
        wall |> Map.get(:detail, %{}) |> stringify() |> Map.put("count", Map.get(wall, :count, 1))
    }

    :ok =
      Lagrange.Tracing.add_event("lagrange.wall", %{
        "lagrange.wall.code" => to_string(code),
        "lagrange.wall.kind" => to_string(attrs.kind)
      })

    case Lagrange.Engine.record_wall(attrs, authorize?: false) do
      {:ok, %RunWall{} = row} -> count_repeat(row, attrs.repaired_at)
      {:error, reason} -> warn(wall, inspect(reason))
    end
  rescue
    error -> warn(wall, Exception.message(error))
  catch
    kind, reason -> warn(wall, "#{inspect(kind)} #{inspect(reason)}")
  end

  def record(wall), do: warn(wall, "a wall names a run and a code")

  # A row the upsert found rather than inserted is a repeat.
  defp count_repeat(%RunWall{} = row, repaired_at) do
    case Ash.Resource.get_metadata(row, :upsert_action) do
      :update ->
        repaired = if repaired_at, do: %{repaired_at: repaired_at}, else: %{}

        case Lagrange.Engine.count_wall_again(row, repaired, authorize?: false) do
          {:ok, _row} -> :ok
          {:error, reason} -> warn(row, inspect(reason))
        end

      _inserted ->
        :ok
    end
  end

  defp stringify(map) when is_map(map), do: Map.new(map, fn {k, v} -> {to_string(k), v} end)

  defp warn(wall, why) do
    Logger.warning(
      "agents: could not record wall #{inspect(Map.get(wall, :code))} for run " <>
        "#{inspect(Map.get(wall, :run_id))}: " <> why
    )

    :ok
  end

  # The window `rerun_after_end` looks back over.
  @rerun_window_minutes 10

  @doc """
  Records `rerun_after_end` on the run of `new_run`'s thread that ended
  within the last ten minutes, naming the new run. Always `:ok`.
  """
  @spec rerun_after_end(Lagrange.Engine.Run.t()) :: :ok
  def rerun_after_end(%Lagrange.Engine.Run{thread_id: nil}), do: :ok

  def rerun_after_end(%Lagrange.Engine.Run{} = new_run) do
    case ended_before(new_run) do
      %Lagrange.Engine.Run{} = previous ->
        record(%{
          run_id: previous.id,
          code: :rerun_after_end,
          detail: %{
            "new_run_id" => new_run.id,
            "terminal_cause" => previous.terminal_cause && to_string(previous.terminal_cause),
            "seconds_after_end" =>
              DateTime.diff(
                new_run.inserted_at || Lagrange.Engine.Clock.now(),
                previous.terminated_at
              )
          }
        })

      nil ->
        :ok
    end
  rescue
    error ->
      Logger.warning(
        "agents: could not look for a rerun of #{new_run.id}: " <> Exception.message(error)
      )

      :ok
  end

  # ⚠️ The platform reads its own runs: the admission already authorized the
  # new run, and this reads only the same thread's.
  defp ended_before(new_run) do
    Lagrange.Engine.Run
    |> Ash.Query.filter(
      thread_id == ^new_run.thread_id and id != ^new_run.id and not is_nil(terminated_at) and
        terminated_at >= ago(@rerun_window_minutes, :minute)
    )
    |> Ash.Query.sort(terminated_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.Query.select([:id, :terminal_cause, :terminated_at])
    |> Ash.read_one!(authorize?: false)
  end

  @doc """
  Records `directive_mid_run` on `run_id` when the run is working: the person
  sent it a directive while it ran. A directive to a run that is not
  `:running` (parked at a gate, admitted, ended) records nothing. Always
  `:ok`.
  """
  @spec directive_mid_run(Ash.UUID.t(), atom()) :: :ok
  def directive_mid_run(run_id, role) do
    running? =
      Lagrange.Engine.Run
      |> Ash.Query.filter(id == ^run_id and state == :running)
      |> Ash.exists?(authorize?: false)

    if running?,
      do:
        record(%{run_id: run_id, code: :directive_mid_run, detail: %{"role" => to_string(role)}}),
      else: :ok
  rescue
    error ->
      Logger.warning(
        "agents: could not record a directive on #{run_id}: " <> Exception.message(error)
      )

      :ok
  end
end
