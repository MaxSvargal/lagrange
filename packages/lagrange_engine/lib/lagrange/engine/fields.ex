defmodule Lagrange.Engine.Fields do
  @moduledoc """
  Casts and checks a set of declared inputs and choices (`engine/FR-454`,
  `agents/FR-482`): each field is cast and constrained by its Ash type, or
  checked against its options, and a missing one takes its resolved default.
  Gate answers and start forms read their fields through it.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Gate.Ask
  alias Lagrange.Engine.Pipeline.Dsl

  @type error :: {atom(), String.t()}

  @doc """
  Each field's value under its string name, dumped for storage, or every
  failing field with a person-readable message. `:run` resolves defaults
  and options, `:gate` the options read from an open gate, and `:scope` is
  handed to a type that exports `checked/3`.
  """
  @spec cast([Dsl.Gate.Input.t() | Dsl.Gate.Choice.t()], map(), keyword()) ::
          {:ok, map()} | {:error, [error()]}
  def cast(fields, params, opts \\ []) do
    params = Map.new(params, fn {key, value} -> {to_string(key), value} end)

    {values, errors} =
      Enum.reduce(fields, {%{}, []}, fn field, {values, errors} ->
        case value(field, opts, Map.get(params, to_string(field.name))) do
          :omit -> {values, errors}
          {:ok, value} -> {Map.put(values, to_string(field.name), value), errors}
          {:error, message} -> {values, [{field.name, message} | errors]}
        end
      end)

    case errors do
      [] -> {:ok, values}
      _refused -> {:error, Enum.reverse(errors)}
    end
  end

  defp value(%Dsl.Gate.Input{} = input, opts, raw) do
    given =
      case blank(raw) do
        nil -> Ask.resolve(input.default, opts[:run])
        given -> given
      end

    case given do
      nil -> if input.optional?, do: :omit, else: {:error, "is required"}
      given -> typed(input, given, opts[:scope])
    end
  end

  defp value(%Dsl.Gate.Choice{} = choice, opts, raw) do
    options =
      for option <- Ask.options(choice.from, opts[:run], opts[:gate]) || [],
          do: option_id(option)

    given =
      case blank(raw) do
        nil when choice.default == :all -> options
        nil -> Ask.resolve(choice.default, opts[:run])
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

  defp typed(%{type: type, constraints: constraints}, given, scope) do
    with {:ok, constraints} <- init(type, constraints),
         {:ok, cast} <- Ash.Type.cast_input(type, given, constraints),
         {:ok, constrained} <- Ash.Type.apply_constraints(type, cast, constraints),
         {:ok, checked} <- checked(type, constrained, constraints, scope),
         {:ok, dumped} <- Ash.Type.dump_to_embedded(type, checked, constraints) do
      {:ok, dumped}
    else
      :error -> {:error, "is invalid"}
      {:error, error} -> {:error, message(error)}
    end
  end

  defp checked(type, value, constraints, scope),
    do: check(Ash.Type.get_type(type), value, constraints, scope)

  defp check({:array, type}, values, constraints, scope) when is_list(values) do
    items = Keyword.get(constraints, :items, [])

    values
    |> Enum.reduce_while({:ok, []}, fn value, {:ok, checked} ->
      case check(type, value, items, scope) do
        {:ok, value} -> {:cont, {:ok, [value | checked]}}
        error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, checked} -> {:ok, Enum.reverse(checked)}
      error -> error
    end
  end

  defp check(type, value, constraints, scope) do
    if is_atom(type) and Code.ensure_loaded?(type) and function_exported?(type, :checked, 3),
      do: type.checked(value, constraints, scope),
      else: {:ok, value}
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
