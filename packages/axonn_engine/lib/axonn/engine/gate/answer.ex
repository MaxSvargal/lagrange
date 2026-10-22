defmodule Axonn.Engine.Gate.Answer do
  @moduledoc """
  Reads an answer to a gate by action (`agents/FR-454`): each field the
  action takes is cast and constrained by its Ash type, or checked against
  the run's options, and a missing one takes its resolved default. A key the
  gate does not declare is dropped and logged, never refused.
  """

  require Logger

  alias Axonn.Engine.Gate.Ask
  alias Axonn.Engine.Gate.InvalidAnswer
  alias Axonn.Engine.Pipeline.Dsl
  alias Axonn.Engine.Pipelines

  @doc """
  The declared action named `action` and the decision it records:
  `"action"` and each value under its string name, dumped for storage. A
  `nil` action is the gate's first declared one.
  """
  @spec cast(map(), map(), atom() | String.t() | nil, map()) ::
          {:ok, Dsl.Gate.Action.t(), map()} | {:error, InvalidAnswer.t()}
  def cast(gate, run, action, params) do
    params = stringified(params)
    declared = Pipelines.gate_declaration(run, gate.kind)

    with {:ok, chosen} <- chosen(gate, declared, action) do
      drop_undeclared(gate, declared, params)
      read(gate, run, declared, chosen, params)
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

  defp read(gate, run, declared, action, params) do
    {values, errors} =
      declared
      |> taken(action)
      |> Enum.reduce({%{}, []}, fn field, {values, errors} ->
        case value(field, run, Map.get(params, to_string(field.name))) do
          :omit -> {values, errors}
          {:ok, value} -> {Map.put(values, to_string(field.name), value), errors}
          {:error, message} -> {values, [{field.name, message} | errors]}
        end
      end)

    case errors do
      [] -> {:ok, action, Map.put(values, "action", to_string(action.name))}
      _refused -> {:error, invalid(gate, action.name, Enum.reverse(errors))}
    end
  end

  defp taken(declared, %{inputs: :all}), do: declared.inputs ++ declared.choices

  defp taken(declared, %{inputs: names}),
    do: Enum.filter(declared.inputs ++ declared.choices, &(&1.name in names))

  defp value(%Dsl.Gate.Input{} = input, run, raw) do
    given =
      case blank(raw) do
        nil -> Ask.resolve(input.default, run)
        given -> given
      end

    case given do
      nil -> if input.optional?, do: :omit, else: {:error, "is required"}
      given -> typed(input, given)
    end
  end

  defp value(%Dsl.Gate.Choice{} = choice, run, raw) do
    options = for option <- Ask.resolve(choice.from, run) || [], do: option_id(option)

    given =
      case blank(raw) do
        nil when choice.default == :all -> options
        nil -> Ask.resolve(choice.default, run)
        given -> given
      end

    picked(choice, options, given)
  end

  defp picked(choice, _options, nil),
    do: if(choice.optional?, do: :omit, else: {:error, "is required"})

  defp picked(%{many?: true}, options, given) do
    ids = given |> List.wrap() |> Enum.map(&to_string/1) |> Enum.reject(&(&1 == ""))

    case Enum.reject(ids, &(&1 in options)) do
      [] -> {:ok, ids}
      unknown -> {:error, "has #{Enum.join(unknown, ", ")}, which is not among the options"}
    end
  end

  defp picked(_choice, options, given) when is_binary(given) or is_atom(given) do
    id = to_string(given)
    if id in options, do: {:ok, id}, else: {:error, "is not one of the options"}
  end

  defp picked(_choice, _options, _given), do: {:error, "takes one option"}

  defp typed(%{type: type, constraints: constraints}, given) do
    with {:ok, constraints} <- init(type, constraints),
         {:ok, cast} <- Ash.Type.cast_input(type, given, constraints),
         {:ok, constrained} <- Ash.Type.apply_constraints(type, cast, constraints),
         {:ok, dumped} <- Ash.Type.dump_to_embedded(type, constrained, constraints) do
      {:ok, dumped}
    else
      :error -> {:error, "is invalid"}
      {:error, error} -> {:error, message(error)}
    end
  end

  defp init(type, constraints) do
    case Ash.Type.init(type, constraints) do
      {:ok, constraints} -> {:ok, constraints}
      {:error, _reason} -> {:ok, constraints}
    end
  end

  defp blank(nil), do: nil
  defp blank(""), do: nil
  defp blank(value), do: value

  defp option_id(option), do: to_string(Map.get(option, :id, Map.get(option, "id")))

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

  @doc "A person-readable message from an Ash type's error, its template filled."
  @spec message(term()) :: String.t()
  def message(error) when is_binary(error), do: error
  def message(%{__exception__: true} = error), do: Exception.message(error)

  def message([first | _rest] = errors) when is_list(first),
    do: Enum.map_join(errors, ", ", &message/1)

  def message([{_key, _value} | _rest] = error) do
    template = Keyword.get(error, :message, "is invalid")

    error
    |> Keyword.delete(:message)
    |> Enum.reduce(to_string(template), fn {key, value}, text ->
      String.replace(text, "%{#{key}}", text(value))
    end)
  end

  def message(_error), do: "is invalid"

  defp text(value) do
    if String.Chars.impl_for(value), do: to_string(value), else: inspect(value)
  end
end
