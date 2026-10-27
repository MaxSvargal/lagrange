defmodule Lagrange.Engine.Gate.Answer do
  @moduledoc """
  Reads an answer to a gate by action (`engine/FR-454`): the fields the
  action takes are cast by `Lagrange.Engine.Fields`. A key the gate does not
  declare is dropped and logged, never refused.
  """

  require Logger

  alias Lagrange.Engine.Fields
  alias Lagrange.Engine.Gate.InvalidAnswer
  alias Lagrange.Engine.Pipeline.Dsl
  alias Lagrange.Engine.Pipelines

  @doc """
  The declared action named `action` and the decision it records:
  `"action"` and each value under its string name, dumped for storage. A
  `nil` action is the gate's first declared one. `scope` is handed to a
  field type that checks its value against the answerer's tenant.
  """
  @spec cast(map(), map(), atom() | String.t() | nil, map(), term()) ::
          {:ok, Dsl.Gate.Action.t(), map()} | {:error, InvalidAnswer.t()}
  def cast(gate, run, action, params, scope \\ nil) do
    params = stringified(params)
    declared = Pipelines.gate_declaration(run, gate.kind)

    with {:ok, chosen} <- chosen(gate, declared, action) do
      drop_undeclared(gate, declared, params)
      read(gate, run, declared, chosen, params, scope)
    end
  end

  @doc false
  @spec as_given(map(), map(), atom() | String.t() | nil, map()) ::
          {:ok, Dsl.Gate.Action.t(), map()} | {:error, InvalidAnswer.t()}
  def as_given(gate, run, action, params) do
    with {:ok, chosen} <- chosen(gate, Pipelines.gate_declaration(run, gate.kind), action) do
      {:ok, chosen, Map.put(stringified(params), "action", to_string(chosen.name))}
    end
  end

  defp chosen(_gate, %{actions: [first | _]}, nil), do: {:ok, first}

  defp chosen(gate, declared, action) do
    case declared && Enum.find(declared.actions, &(to_string(&1.name) == to_string(action))) do
      %Dsl.Gate.Action{} = chosen -> {:ok, chosen}
      nil -> {:error, invalid(gate, action, action: "is not an answer this question takes")}
    end
  end

  defp stringified(params), do: Map.new(params, fn {key, value} -> {to_string(key), value} end)

  defp read(gate, run, declared, action, params, scope) do
    case Fields.cast(taken(declared, action), params, run: run, gate: gate, scope: scope) do
      {:ok, values} -> {:ok, action, Map.put(values, "action", to_string(action.name))}
      {:error, errors} -> {:error, invalid(gate, action.name, errors)}
    end
  end

  defp taken(declared, %{inputs: :all}), do: declared.inputs ++ declared.choices

  defp taken(declared, %{inputs: names}),
    do: Enum.filter(declared.inputs ++ declared.choices, &(&1.name in names))

  defp drop_undeclared(gate, declared, params) do
    names = for field <- declared.inputs ++ declared.choices, do: to_string(field.name)

    case Map.keys(params) -- ["action" | names] do
      [] ->
        :ok

      dropped ->
        Logger.warning(
          "gate #{gate.id} (#{gate.kind}): dropped answer keys it does not declare: " <>
            Enum.join(dropped, ", ")
        )
    end
  end

  defp invalid(gate, action, errors),
    do: %InvalidAnswer{gate_id: gate.id, action: action, errors: errors}
end
