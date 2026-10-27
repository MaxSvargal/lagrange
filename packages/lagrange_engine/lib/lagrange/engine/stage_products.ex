defmodule Lagrange.Engine.StageProducts do
  @moduledoc """
  A stage's products -- its `output`, `plan`, `self_check_detail` and
  `size` -- read from its engine artifacts (`engine/FR-436`). A stage an
  action returned carries the products it recorded; any other is read once
  and the answer kept on the stage it was read for.
  """
  @moduledoc tier: :internal
  require Ash.Query

  alias Lagrange.Engine.Artifact

  @types [
    output: :stage_output,
    plan: :stage_plan,
    self_check_detail: :self_check_detail,
    size: :size
  ]
  @fields Keyword.keys(@types)
  @by_type Map.new(@types, fn {field, type} -> {type, field} end)

  @type field :: :output | :plan | :self_check_detail | :size
  @type products :: %{field() => map() | nil}

  @spec fields() :: [field()]
  def fields, do: @fields

  @doc "The artifact type that holds `field`."
  @spec type(field()) :: atom()
  def type(field), do: Keyword.fetch!(@types, field)

  @doc "The stage's `field` product, or `nil`."
  @spec get(map(), field()) :: map() | nil
  def get(stage, field) when field in @fields, do: stage |> all() |> Map.get(field)

  @doc "Every product of the stage, `nil` for one it has none of; one the stage carries itself wins."
  @spec all(map()) :: products()
  def all(%{__metadata__: %{products: products}} = stage), do: own(stage, products)

  def all(%{id: id} = stage) when is_binary(id),
    do: own(stage, id |> List.wrap() |> read() |> Map.get(id, empty()))

  def all(unsaved), do: own(unsaved, empty())

  @doc "`stage` with each product set on it under its own key, as the stage hooks read it."
  @spec view(map()) :: map()
  def view(stage), do: Map.merge(stage, all(stage))

  @doc "The stages with their products kept on each, in one read."
  @spec load([map()]) :: [map()]
  def load([]), do: []

  def load(stages) when is_list(stages) do
    products = stages |> Enum.map(& &1.id) |> read()
    Enum.map(stages, &keep(&1, Map.get(products, &1.id, empty())))
  end

  @doc "Each stage's `field` product by stage id, in one read of that type only."
  @spec of([Ecto.UUID.t()], field()) :: %{Ecto.UUID.t() => map()}
  def of([], _field), do: %{}

  def of(ids, field) when field in @fields do
    Artifact
    |> Ash.Query.filter(stage_id in ^ids and type == ^type(field))
    |> Ash.Query.select([:stage_id, :content])
    |> Ash.Query.sort(id: :asc)
    |> Ash.read!(authorize?: false)
    |> Map.new(&{&1.stage_id, &1.content})
  end

  @doc "`stage` with its products kept on it, read when it keeps none."
  @spec loaded(map()) :: map()
  def loaded(%{__metadata__: %{products: _}} = stage), do: stage
  def loaded(%{id: id} = stage) when is_binary(id), do: hd(load([stage]))
  def loaded(stage), do: stage

  @doc "`to`, a later read of the same stage, with the products `from` keeps."
  @spec carry(map(), map()) :: map()
  def carry(to, %{__metadata__: %{products: products}}), do: keep(to, products)
  def carry(to, _from), do: to

  @doc """
  `stage` with `products` kept on it, over the products `prior` is known to
  hold; with nothing known, the stage keeps none and `get/2` reads them.
  """
  @spec put(map(), products() | :unknown, map()) :: map()
  def put(stage, :unknown, _given), do: stage
  def put(stage, prior, given), do: keep(stage, Map.merge(prior, normal(given)))

  @doc "The products kept on `stage`, `empty()` for a new one, else `:unknown`."
  @spec known(map(), boolean()) :: products() | :unknown
  def known(_stage, true = _created?), do: empty()
  def known(%{__metadata__: %{products: products}}, _created?), do: products
  def known(_stage, _created?), do: :unknown

  @doc "No products."
  @spec empty() :: products()
  def empty, do: Map.new(@fields, &{&1, nil})

  @doc "The products among `params`, without the ones given as `nil`."
  @spec given(map()) :: products()
  def given(params) do
    for field <- @fields,
        value = Map.get(params, field),
        not is_nil(value),
        into: %{},
        do: {field, value}
  end

  defp own(stage, products),
    do: Map.new(products, fn {field, value} -> {field, carried(stage, field) || value} end)

  defp carried(stage, field) do
    case Map.get(stage, field) do
      %Ash.NotLoaded{} -> nil
      value -> value
    end
  end

  defp keep(%{__metadata__: metadata} = stage, products),
    do: %{stage | __metadata__: Map.put(metadata, :products, products)}

  defp keep(stage, _products), do: stage

  defp normal(given), do: Map.new(given, fn {field, value} -> {field, json(value)} end)

  defp json(value), do: value |> Jason.encode!() |> Jason.decode!()

  defp read(ids) do
    types = Keyword.values(@types)

    Artifact
    |> Ash.Query.filter(stage_id in ^ids and type in ^types)
    |> Ash.Query.select([:stage_id, :type, :content])
    |> Ash.Query.sort(id: :asc)
    |> Ash.read!(authorize?: false)
    |> Enum.reduce(%{}, fn row, acc ->
      field = Map.fetch!(@by_type, row.type)

      Map.update(
        acc,
        row.stage_id,
        Map.put(empty(), field, row.content),
        &Map.put(&1, field, row.content)
      )
    end)
  end
end
