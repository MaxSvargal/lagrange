defmodule Lagrange.Extension.Points do
  @moduledoc """
  Gathers the contributions to one extension point in the fixed layer order
  and merges them by the point's declared merge (`platform/FR-266`).

  A point's declaration is a keyword list or map with `id` (its requirement),
  `merge` (`:append`, `:merge` or `:single`), and optionally `name` (used in
  refusals instead of `id`), `schema` (a `Spark.Options` type every
  contribution is validated against), `override` (the later layers a `:single`
  point lets replace an earlier value) and `deprecated` (`platform/FR-269`).

  A contribution is `{contributor, value}`, where the contributor is
  `:kernel`, `{:extension, module}`, `:product` or `:host`.
  """
  @moduledoc tier: :extension

  @layers [:kernel, :extension, :product, :host]

  @type contributor :: :kernel | {:extension, module()} | :product | :host
  @type contribution :: {contributor(), term()}

  @doc """
  The point's merged value, or a refusal naming the point, the contributor,
  the field and the expected shape. Contributions are taken in layer order:
  kernel, registered extensions in the order given, product, host.
  A deprecated point warns once per VM, naming its replacement and removal
  task; `warn:` receives that warning instead of `IO.warn/2`.
  """
  @spec gather(keyword() | map(), [contribution()], keyword()) ::
          {:ok, term()} | {:error, String.t()}
  def gather(declaration, contributions, opts \\ []) do
    point = Map.new(declaration)
    ordered = Enum.sort_by(contributions, fn {who, _} -> rank(who) end)

    with :ok <- validate_all(point, ordered) do
      warn_deprecated(point, ordered, opts)
      merge(point, Map.fetch!(point, :merge), ordered)
    end
  end

  defp rank(:kernel), do: 0
  defp rank({:extension, _}), do: 1
  defp rank(:product), do: 2
  defp rank(:host), do: 3

  defp rank(other) do
    raise ArgumentError,
          "unknown contributor #{inspect(other)}, expected one of #{inspect(@layers)}"
  end

  defp validate_all(point, ordered) do
    Enum.reduce_while(ordered, :ok, fn {who, value}, :ok ->
      case validate(point, who, value) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp validate(%{merge: :append} = point, who, value) when not is_list(value),
    do: refuse(point, who, "expected a list, got: #{inspect(value)}")

  defp validate(%{merge: :merge} = point, who, value) when not is_map(value),
    do: refuse(point, who, "expected a map, got: #{inspect(value)}")

  defp validate(%{schema: schema} = point, who, value) when not is_nil(schema) do
    case Spark.Options.validate([value: value], value: option(point.merge, schema)) do
      {:ok, _} -> :ok
      {:error, error} -> refuse(point, who, Exception.message(error))
    end
  end

  defp validate(_point, _who, _value), do: :ok

  defp option(:append, schema), do: [type: {:list, schema}]

  defp option(_merge, {type, keys}) when type in [:keyword_list, :non_empty_keyword_list, :map],
    do: [type: type, keys: keys]

  defp option(_merge, schema), do: [type: schema]

  defp merge(_point, :append, ordered) do
    {:ok, ordered |> Enum.flat_map(&elem(&1, 1)) |> Enum.uniq()}
  end

  defp merge(point, :merge, ordered) do
    Enum.reduce_while(ordered, {:ok, %{}, %{}}, fn {who, map}, {:ok, acc, owners} ->
      case Enum.find(map, fn {key, value} -> Map.has_key?(acc, key) and acc[key] != value end) do
        nil ->
          owners = Enum.reduce(Map.keys(map), owners, &Map.put_new(&2, &1, who))
          {:cont, {:ok, Map.merge(acc, map), owners}}

        {key, _} ->
          {:halt,
           {:error,
            "extension point #{name(point)}: #{label(owners[key])} and #{label(who)} " <>
              "both give the key #{inspect(key)} different values"}}
      end
    end)
    |> case do
      {:ok, merged, _owners} -> {:ok, merged}
      error -> error
    end
  end

  defp merge(point, :single, ordered) do
    allowed = point |> Map.get(:override, []) |> List.wrap()

    Enum.reduce_while(ordered, :none, fn {who, value}, acc ->
      case acc do
        :none ->
          {:cont, {:set, who, value}}

        {:set, first, _} ->
          if layer(who) in allowed and layer(who) != layer(first),
            do: {:cont, {:set, who, value}},
            else:
              {:halt,
               {:error,
                "extension point #{name(point)}: #{label(first)} and #{label(who)} " <>
                  "both give the single value"}}
      end
    end)
    |> case do
      :none -> {:ok, nil}
      {:set, _, value} -> {:ok, value}
      error -> error
    end
  end

  defp merge(point, other, _ordered),
    do: {:error, "extension point #{name(point)}: unknown merge #{inspect(other)}"}

  defp warn_deprecated(%{deprecated: deprecated} = point, [_ | _], opts)
       when is_list(deprecated) or is_map(deprecated) do
    deprecated = Map.new(deprecated)

    message =
      "extension point #{name(point)} is deprecated: use #{deprecated[:replacement]}; " <>
        "removed by task #{deprecated[:removal_task]}"

    key = {__MODULE__, :warned, name(point)}

    if :persistent_term.get(key, false) == false do
      :persistent_term.put(key, true)
      Keyword.get(opts, :warn, &IO.warn(&1, [])).(message)
    end

    :ok
  end

  defp warn_deprecated(_point, _ordered, _opts), do: :ok

  defp refuse(point, who, detail) do
    {:error,
     "extension point #{name(point)}: the #{label(who)} contribution is invalid: #{detail}"}
  end

  defp name(point), do: Map.get(point, :name) || Map.fetch!(point, :id)

  defp layer({:extension, _}), do: :extension
  defp layer(layer), do: layer

  defp label({:extension, module}), do: "extension #{inspect(module)}"
  defp label(layer), do: Atom.to_string(layer)
end
