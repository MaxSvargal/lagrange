if Mix.env() == :test do
  defmodule Lagrange.Examples.Draw do
    @moduledoc """
    A drawn field of an example (`verification/FR-1246`): `draw(generator)`
    in a row's fields makes the row a property under the gate's profile, its
    other fields fixed. A failure prints the row as written, each drawn field
    its shrunk literal.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.Properties

    defstruct [:index, :generator]

    @type t :: %__MODULE__{index: non_neg_integer(), generator: StreamData.t(term())}

    @doc "`fields` with each `draw(generator)` numbered in reading order, and how many there are."
    @spec number(Macro.t()) :: {Macro.t(), non_neg_integer()}
    def number(fields) do
      Macro.prewalk(fields, 0, fn
        {:draw, _meta, [generator]}, index ->
          {quote(do: Lagrange.Examples.Draw.at(unquote(generator), unquote(index))), index + 1}

        other, index ->
          {other, index}
      end)
    end

    @doc false
    @spec at(StreamData.t(term()), non_neg_integer()) :: t()
    def at(generator, index), do: %__MODULE__{index: index, generator: generator}

    @doc """
    Decimals from `min:` to `max:` with `places:` (default 2) decimal places,
    each bound drawn often, shrinking towards `min:`.
    """
    @spec decimal(keyword()) :: StreamData.t(Decimal.t())
    def decimal(opts) do
      places = Keyword.get(opts, :places, 2)
      [low, high] = for key <- [:min, :max], do: unit(Keyword.fetch!(opts, key), places)

      StreamData.frequency([
        {1, StreamData.constant(high)},
        {1, StreamData.constant(low)},
        {3, StreamData.integer(low..high)}
      ])
      |> StreamData.map(&scaled(&1, places))
    end

    defp unit(value, places) do
      value
      |> Decimal.new()
      |> Decimal.mult(Integer.pow(10, places))
      |> Decimal.to_integer()
    end

    defp scaled(units, places) do
      value =
        units |> Decimal.new() |> Decimal.div(Integer.pow(10, places)) |> Decimal.normalize()

      value |> Decimal.to_string(:normal) |> Decimal.new()
    end

    @doc "The drawn fields of `values`, by index."
    @spec draws(term()) :: [t()]
    def draws(%__MODULE__{} = draw), do: [draw]
    def draws(list) when is_list(list), do: Enum.flat_map(list, &draws/1)
    def draws({key, item}), do: draws(key) ++ draws(item)

    def draws(map) when is_map(map) and not is_struct(map),
      do: Enum.flat_map(map, fn {key, item} -> draws(key) ++ draws(item) end)

    def draws(_literal), do: []

    @doc "`values` with each drawn field replaced by its value in `drawn`, by index."
    @spec fill(term(), map()) :: term()
    def fill(%__MODULE__{index: index}, drawn), do: Map.fetch!(drawn, index)
    def fill(list, drawn) when is_list(list), do: Enum.map(list, &fill(&1, drawn))
    def fill({key, item}, drawn), do: {fill(key, drawn), fill(item, drawn)}

    def fill(map, drawn) when is_map(map) and not is_struct(map),
      do: Map.new(map, fn {key, item} -> {fill(key, drawn), fill(item, drawn)} end)

    def fill(literal, _drawn), do: literal

    @doc "`values` with each drawn field one fixed draw, for an example derived from the row."
    @spec sample(term()) :: term()
    def sample(values) do
      drawn =
        for %{index: index, generator: generator} <- draws(values), into: %{} do
          {index, generator |> StreamData.seeded(0) |> Enum.at(0)}
        end

      fill(values, drawn)
    end

    @doc "Runs `row` as a property when it draws a field, else once with its values."
    @spec run(map(), map(), (map() -> term())) :: :ok
    def run(%{values: values} = row, context, run) do
      case draws(values) do
        [] ->
          run.(values)

        draws ->
          generator = draws |> Map.new(&{&1.index, &1.generator}) |> StreamData.fixed_map()

          Properties.check(row.key, generator, context, &literal(row, &1), fn drawn ->
            run.(fill(values, drawn))
            :ok
          end)
      end
    end

    @doc "The row of `row` as source, each `draw(...)` its value in `drawn`."
    @spec literal(map(), map()) :: String.t()
    def literal(%{name: name, row: row, outcome: outcome}, drawn) do
      {fields, _count} =
        Macro.prewalk(row, 0, fn
          {:draw, _meta, [_generator]}, index -> {source(drawn[index]), index + 1}
          other, index -> {other, index}
        end)

      "#{inspect(name)}, #{Macro.to_string(fields)} -> #{inspect(outcome)}"
    end

    defp source(value) do
      text = inspect(value, limit: :infinity, printable_limit: :infinity)

      case Code.string_to_quoted(text) do
        {:ok, quoted} -> quoted
        {:error, _unreadable} -> text
      end
    end
  end
end
