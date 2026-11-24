defmodule Lagrange.Resource.Invariants.Rows do
  @moduledoc "Reads the rows of `on` where `holds` is false (`platform/FR-127`)."
  @moduledoc tier: :internal

  alias Ash.Resource.Info
  alias Lagrange.Resource.Invariants.Invariant

  require Ash.Expr
  require Ash.Query

  @type key :: term()
  @type broken :: %{key: key(), values: %{String.t() => term()}}

  @doc "The keys of the `on` rows `result` of an `after` action touched."
  @spec touched(Invariant.t(), Ash.Resource.record(), Ash.Changeset.t()) :: [key()]
  def touched(%Invariant{keys: nil, on: on}, result, _changeset), do: [key(on, result)]

  def touched(%Invariant{keys: {module, fun}}, result, changeset),
    do: module |> apply(fun, [result, changeset]) |> List.wrap() |> Enum.uniq()

  @doc """
  The broken rows among `keys`, or of every row with `:all`, in `tenant`: those
  where `holds` is false, then those the `scan` module names.
  """
  @spec broken(Invariant.t(), term(), [key()] | :all) :: {:ok, [broken()]} | {:error, term()}
  def broken(_invariant, _tenant, []), do: {:ok, []}

  def broken(%Invariant{} = invariant, tenant, keys) do
    with {:ok, rows} <- read(invariant, tenant, keys) do
      {:ok, rows ++ scanned(invariant, tenant, keys)}
    end
  end

  @doc "Whether a row of `resource` belongs to one tenant."
  @spec tenanted?(module()) :: boolean()
  def tenanted?(resource),
    do: Info.multitenancy_strategy(resource) != nil or tenant_column(resource) != nil

  defp tenant_column(resource) do
    case Spark.Dsl.Extension.get_opt(resource, [:tenant_content], :key, nil) do
      nil -> if Info.attribute(resource, :tenant_id), do: :tenant_id
      key -> key
    end
  end

  defp read(%Invariant{on: on, holds: holds} = invariant, tenant, keys) do
    refs = Enum.map(Ash.Filter.list_refs(holds), &(&1.relationship_path ++ [name(&1.attribute)]))

    on
    |> Ash.Query.for_read(Info.primary_action!(on, :read).name, %{},
      tenant: tenant,
      context: context(tenant),
      authorize?: false
    )
    |> among(invariant, keys)
    |> Ash.Query.filter(not (^holds))
    |> Ash.Query.load(Enum.map(refs, &loaded/1))
    |> Ash.read(page: false)
    |> case do
      {:ok, rows} ->
        {:ok, for(row <- rows, do: %{key: key(on, row), values: Map.new(refs, &value(row, &1))})}

      {:error, error} ->
        {:error, error}
    end
  end

  defp among(query, %Invariant{on: on}, :all) do
    case {Info.multitenancy_strategy(on), tenant_column(on), query.tenant} do
      {nil, column, tenant} when column != nil and tenant != nil ->
        Ash.Query.do_filter(query, [{column, tenant}])

      _filtered_by_ash ->
        query
    end
  end

  defp among(query, %Invariant{on: on}, keys) do
    case Info.primary_key(on) do
      [field] -> Ash.Query.do_filter(query, [{field, [in: keys]}])
      _fields -> Ash.Query.do_filter(query, or: Enum.map(keys, &Map.to_list/1))
    end
  end

  defp context(tenant) when is_binary(tenant), do: %{tenant_id: tenant}
  defp context(_tenant), do: %{}

  @doc "The primary key of `row`: its value, or a map where it has several fields."
  @spec key(module(), Ash.Resource.record()) :: key()
  def key(on, row) do
    case Info.primary_key(on) do
      [field] -> Map.fetch!(row, field)
      fields -> Map.take(row, fields)
    end
  end

  defp scanned(%Invariant{scan: nil}, _tenant, _keys), do: []
  defp scanned(%Invariant{scan: scan} = i, tenant, keys), do: scan.violations(i, tenant, keys)

  defp loaded([field]), do: field
  defp loaded([step | path]), do: {step, [loaded(path)]}

  defp value(row, path) do
    values = Enum.reduce(path, [row], fn step, rows -> Enum.flat_map(rows, &step(&1, step)) end)
    {Enum.join(path, "."), if(match?([_], values), do: hd(values), else: values)}
  end

  defp step(row, step) do
    case Map.get(row, step) do
      rows when is_list(rows) -> rows
      value -> [value]
    end
  end

  defp name(%{name: name}), do: name
  defp name(name), do: name
end
