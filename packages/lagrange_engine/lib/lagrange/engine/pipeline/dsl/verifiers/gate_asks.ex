defmodule Lagrange.Engine.Pipeline.Dsl.Verifiers.GateAsks do
  @moduledoc """
  A gate's ask is whole (`agents/FR-453`): every gate declares an
  action, its fields have one name each, a `render` module renders, an effect
  names a declared stage or role, an action takes declared fields, and an
  input's type and constraints resolve in Ash. A flow's gate may also skip,
  rerun, replace or roll back the step that asks (`agents/FR-476`, `FR-477`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Engine.Pipeline.Dsl.Gate
  alias Lagrange.Engine.Pipeline.Dsl.StageEntity
  alias Lagrange.Engine.Pipeline.Dsl.Verifiers.Support
  alias Spark.Dsl.Verifier

  @ash_type Ash.Type

  @impl Spark.Dsl.Verifier
  def verify(dsl), do: dsl |> errors(:compiled) |> Support.verdict()

  @spec errors(map(), Support.mode()) :: [Spark.Error.DslError.t()]
  def errors(dsl, mode) do
    flow? = Verifier.get_persisted(dsl, :flow_native?, false)

    stages =
      for(%StageEntity{role: role} <- Verifier.get_entities(dsl, [:pipeline]), do: role) ++
        for step <- Verifier.get_persisted(dsl, :flow_steps, []), do: step.name

    for %Gate{} = gate <- Verifier.get_entities(dsl, [:gates]),
        message <- gate_errors(gate, {stages, flow?}, mode),
        do:
          Support.error(dsl, [:gates, :gate, gate.name], "gate #{inspect(gate.name)}: #{message}")
  end

  defp gate_errors(gate, stages, mode) do
    no_action(gate) ++
      duplicates(gate) ++
      render(gate, mode) ++
      Enum.flat_map(gate.actions, &action(&1, gate, stages)) ++
      Enum.flat_map(gate.inputs, &input/1)
  end

  defp no_action(%Gate{actions: [_ | _]}), do: []

  defp no_action(_gate), do: ["declares no action"]

  defp duplicates(gate) do
    (gate.inputs ++ gate.choices)
    |> Enum.frequencies_by(& &1.name)
    |> Enum.filter(fn {_name, count} -> count > 1 end)
    |> Enum.map(fn {name, _count} -> "field #{inspect(name)} is declared more than once" end)
  end

  defp render(%Gate{render: nil}, _mode), do: []

  defp render(%Gate{render: module}, mode) do
    case Support.available(module, mode) do
      :unknown ->
        []

      :no ->
        ["render module #{inspect(module)} does not exist, so it has no render/1"]

      :yes ->
        if function_exported?(module, :render, 1),
          do: [],
          else: ["render module #{inspect(module)} exports no render/1"]
    end
  end

  defp action(action, gate, stages) do
    fields = Enum.map(gate.inputs ++ gate.choices, & &1.name)
    effect(action, stages) ++ action_inputs(action, fields)
  end

  defp effect(%{effect: effect}, _stages) when effect in [:resume, :cancel], do: []
  defp effect(%{effect: {:reruns, :origin}}, _stages), do: []
  defp effect(%{effect: effect}, {_stages, true}) when effect in [:skip, :rollback], do: []

  defp effect(%{effect: {:rerun, keys}}, {_stages, true}) when is_list(keys), do: []
  defp effect(%{effect: {:replace, key}}, {_stages, true}) when is_atom(key), do: []

  defp effect(%{name: name, effect: {kind, target}}, {stages, _flow?})
       when kind in [:reruns, :skip_to] and is_atom(target) do
    if target in stages,
      do: [],
      else: ["action #{inspect(name)}: #{kind} names #{inspect(target)}, which no stage runs"]
  end

  defp effect(%{name: name, effect: other}, _stages) do
    [
      "action #{inspect(name)}: effect #{inspect(other)} is not :resume, {:reruns, role}, " <>
        "{:skip_to, stage} or :cancel; a flow's gate may also :skip, {:rerun, keys}, " <>
        "{:replace, key} or :rollback"
    ]
  end

  defp action_inputs(%{inputs: :all}, _fields), do: []

  defp action_inputs(%{name: name, inputs: inputs}, fields) when is_list(inputs) do
    for input <- inputs, input not in fields do
      "action #{inspect(name)} takes #{inspect(input)}, which the gate does not declare"
    end
  end

  defp action_inputs(%{name: name, inputs: other}, _fields),
    do: ["action #{inspect(name)}: inputs #{inspect(other)} is neither :all nor a list"]

  defp input(%{name: name, type: type, constraints: constraints}) do
    if Code.ensure_loaded?(@ash_type) do
      if apply(@ash_type, :ash_type?, [apply(@ash_type, :get_type, [type])]) do
        case apply(@ash_type, :init, [type, constraints]) do
          {:error, reason} ->
            ["input #{inspect(name)}: constraints refused: #{reason_text(reason)}"]

          _initialised ->
            []
        end
      else
        ["input #{inspect(name)}: type #{inspect(type)} is not an Ash type"]
      end
    else
      []
    end
  end

  defp reason_text(reason) when is_binary(reason), do: reason
  defp reason_text(reason), do: inspect(reason)
end
