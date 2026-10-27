defmodule Lagrange.Engine.Walls.AtStageFinish do
  @moduledoc """
  The walls recognised when a stage finishes (`agents/FR-291`):
  `repeated_tool_call` and `edit_drought` over the
  stage's own `:tool_call` events, and `same_verifier_failure` against the
  run's previous verifier stage.

  Called by `Lagrange.Engine.StageSettlement.finish/4` after `:finish`. Never
  raises and never changes what the stage settles to.

  ⚠️ The stage's tool calls are read in pages of `@page` by `seq`, folding as
  it goes: a long coder stage can hold thousands of them.
  """
  @moduledoc tier: :internal

  require Ash.Query
  require Logger

  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.RunEvent
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.StageProducts
  alias Lagrange.Engine.Walls
  alias Lagrange.Engine.Walls.Detect

  @page 500

  @doc "Records the walls `stage` hit. Always `:ok`."
  @spec record(Stage.t()) :: :ok
  def record(%Stage{} = stage) do
    for {code, count, facts} <- stage |> fold() |> Detect.walls() do
      Walls.record(%{
        run_id: stage.run_id,
        stage_id: stage.id,
        code: code,
        count: count,
        detail: facts
      })
    end

    same_verifier_failure(stage)
  rescue
    error -> warn(stage, Exception.message(error))
  catch
    kind, reason -> warn(stage, "#{inspect(kind)} #{inspect(reason)}")
  end

  defp fold(stage), do: fold(stage, Detect.new(stage.role), 0, %{})

  # `seen` holds the ids already folded: a call is announced, then completed,
  # under one id, and only its first sighting is a call.
  defp fold(stage, state, after_seq, seen) do
    events = page(stage, after_seq)

    {state, seen} =
      Enum.reduce(events, {state, seen}, fn event, {state, seen} ->
        call = call(event.payload)

        cond do
          call == nil -> {state, seen}
          Map.has_key?(seen, call.id) -> {state, seen}
          true -> {Detect.step(state, call), Map.put(seen, call.id, true)}
        end
      end)

    if length(events) == @page,
      do: fold(stage, state, List.last(events).seq, seen),
      else: state
  end

  # ⚠️ The platform reads its own records here: the stage is the engine's, and
  # its events are filtered on its own run and id.
  defp page(stage, after_seq) do
    RunEvent
    |> Ash.Query.filter(
      run_id == ^stage.run_id and stage_id == ^stage.id and kind == :tool_call and
        seq > ^after_seq
    )
    |> Ash.Query.sort(seq: :asc)
    |> Ash.Query.limit(@page)
    |> Ash.Query.select([:seq, :payload])
    |> Ash.read!(authorize?: false)
  end

  defp call(%{"tool_use_id" => id, "name" => name, "status" => "invoked"} = payload)
       when is_binary(id) and is_binary(name),
       do: %{id: id, name: name, input: Map.get(payload, "input")}

  defp call(_payload), do: nil

  # The judging stage before this one in the same run, by attempt. Two
  # judging stages in a row that failed on the same set are a wall on the
  # second.
  defp same_verifier_failure(%Stage{role: role} = stage) do
    output = StageProducts.get(stage, :output)

    with [_ | _] = judges <- judges(role),
         set when is_binary(set) <- Detect.failure_set(output),
         %Stage{} = previous <- previous_verifier(stage, judges),
         ^set <- Detect.failure_set(StageProducts.get(previous, :output)) do
      Walls.record(%{
        run_id: stage.run_id,
        stage_id: stage.id,
        code: :same_verifier_failure,
        detail: %{
          "previous_stage_id" => previous.id,
          "failures" => length(output["failures"])
        }
      })
    else
      _different -> :ok
    end
  end

  defp judges(role) do
    judges = Pipelines.roles_with(Pipelines.owner(role), :judges)
    if role in judges, do: judges, else: []
  end

  defp previous_verifier(stage, judges) do
    Stage
    |> Ash.Query.filter(
      run_id == ^stage.run_id and role in ^judges and id != ^stage.id and
        not is_nil(finished_at) and inserted_at <= ^stage.inserted_at
    )
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.Query.select([:id])
    |> Ash.read_one!(authorize?: false)
  end

  defp warn(stage, why) do
    Logger.warning("agents: stage #{stage.id} could not detect its walls: " <> why)
    :ok
  end
end
