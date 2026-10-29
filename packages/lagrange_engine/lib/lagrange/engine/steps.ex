defmodule Lagrange.Engine.Steps do
  @moduledoc """
  Each step of a flow run as one state, and the answers given to its ask
  (`engine/FR-481`): a fold over the run's stages and gates, read by the
  live feed, the shell and `Lagrange.Engine.Test.Report`.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Flow.Info
  alias Lagrange.Engine.Pipelines

  @type state ::
          :pending | :running | :waiting | :asking | :approved | :stale | :skipped | :failed
  @type answer :: %{action: String.t(), inputs: map(), actor: term(), at: DateTime.t()}
  @type entry :: %{
          step: atom(),
          item: non_neg_integer() | nil,
          state: state(),
          history: [answer()]
        }

  @doc """
  One entry per step in declaration order, a map's child once per item it
  ran; `[]` for a run that is not a flow's.
  """
  @spec state(%{run: map(), stages: [map()], gates: [map()]}) :: [entry()]
  def state(%{run: run, stages: stages, gates: gates}) do
    case Pipelines.fetch(run.pipeline) do
      {:ok, module} ->
        if Info.native?(module), do: entries(module, run, stages, gates), else: []

      :error ->
        []
    end
  end

  defp entries(module, run, stages, gates) do
    rows = Enum.group_by(stages, &{&1.role, &1.item})

    Enum.flat_map(Info.all_steps(module), fn step ->
      if Info.map_of(module, step.name) do
        for {{role, item}, own} <- Enum.sort(rows),
            role == step.name,
            is_integer(item),
            do: entry(module, run, step, item, own, gates)
      else
        [entry(module, run, step, nil, Map.get(rows, {step.name, nil}, []), gates)]
      end
    end)
  end

  defp entry(module, run, step, item, rows, gates) do
    ids = MapSet.new(rows, & &1.id)
    own = Enum.filter(gates, &MapSet.member?(ids, &1.stage_id))

    %{
      step: step.name,
      item: item,
      state: of(module, run, step, rows, own),
      history: history(own)
    }
  end

  defp of(module, run, step, rows, gates) do
    chosen = for row <- rows, is_nil(Map.get(row, :variant)), do: row

    case {latest(chosen), latest(rows)} do
      {nil, nil} -> if failed_at?(run, step), do: :failed, else: :pending
      {nil, variant} -> variant_state(variant, gates)
      {row, _any} -> row_state(module, run, step, row, gates)
    end
  end

  defp variant_state(variant, gates) do
    if variant.finished_at && Enum.any?(gates, &(&1.state == :open)),
      do: :asking,
      else: :running
  end

  defp row_state(module, run, step, row, gates) do
    cond do
      row.finished_at == nil and (row.job_ref != nil or row.step_kind in [:wait, :flow]) ->
        :waiting

      row.finished_at == nil ->
        if failed_at?(run, step), do: :failed, else: :running

      row.stale_at != nil ->
        :stale

      row.outcome not in [nil, :ok] ->
        :failed

      true ->
        case standing(module, row, gates) do
          :approved -> :approved
          :skipped -> :skipped
          :undone -> :failed
          _asking_or_unasked -> if step.ask, do: :asking, else: :approved
        end
    end
  end

  @doc """
  Where the ask on the finished `row` stands, from the gates on it:
  `:approved`, `:skipped`, `:asking`, `:unasked`, or `:undone` for a gate
  that closed without an answer that moves the step on.
  """
  @spec standing(module() | map(), map(), [map()]) ::
          :approved | :skipped | :asking | :unasked | :undone
  def standing(pipeline, row, gates) do
    input = row.input || %{}

    if input["replaced"] || Map.has_key?(input, "variant") do
      :approved
    else
      gates
      |> Enum.filter(&(&1.stage_id == row.id))
      |> Enum.max_by(& &1.inserted_at, DateTime, fn -> nil end)
      |> gate_standing(pipeline)
    end
  end

  defp gate_standing(nil, _pipeline), do: :unasked
  defp gate_standing(%{state: :open}, _pipeline), do: :asking

  defp gate_standing(%{state: :decided, kind: kind, decision: decision}, pipeline) do
    case effect(pipeline, kind, (decision || %{})["action"]) do
      :skip -> :skipped
      :resume -> :approved
      _rerun_replace_or_rollback -> :undone
    end
  end

  defp gate_standing(_closed, _pipeline), do: :undone

  defp effect(pipeline, kind, action) do
    with %{actions: actions} <- Pipelines.gate_declaration(pipeline, kind),
         %{effect: effect} <- Enum.find(actions, &(to_string(&1.name) == to_string(action))) do
      effect
    else
      _undeclared -> nil
    end
  end

  defp history(gates) do
    for gate <- Enum.sort_by(gates, & &1.decided_at, &earlier?/2),
        gate.state == :decided do
      decision = gate.decision || %{}

      %{
        action: decision["action"],
        inputs: Map.drop(decision, ["action", "actor"]),
        actor: decision["actor"],
        at: gate.decided_at
      }
    end
  end

  defp earlier?(nil, _other), do: false
  defp earlier?(_one, nil), do: true
  defp earlier?(one, other), do: DateTime.compare(one, other) != :gt

  defp latest([]), do: nil

  defp latest(rows),
    do: Enum.max_by(rows, &{&1.attempt, DateTime.to_unix(&1.inserted_at, :microsecond)})

  defp failed_at?(run, step), do: run.state == :failed and run.failed_stage == step.name
end
