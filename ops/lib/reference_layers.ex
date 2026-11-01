defmodule Ops.ReferenceLayers do
  @moduledoc """
  References between resources and between tables point to the same or a
  lower layer of `ops/contexts.exs` (`platform/FR-032`, `platform/FR-033`).
  """

  @behaviour Gatehouse.Graph.Source

  @compile {:no_warn_undefined, AshPostgres.DataLayer.Info}

  @declaration Path.expand("../contexts.exs", __DIR__)
  @ported Path.expand("../ported_references.exs", __DIR__)

  @layers @declaration
          |> Code.eval_file()
          |> elem(0)
          |> Map.new(fn {name, entry} -> {name, entry[:layer]} end)

  @rank %{l1: 1, l2: 2, l3: 3}

  @type layer :: :l1 | :l2 | :l3
  @type edge :: {term(), atom() | String.t(), term()}

  @doc "The layer of the context named by a module's second segment, or `nil`."
  @spec module_layer(module()) :: layer() | nil
  def module_layer(module) when is_atom(module) do
    case inspect(module) |> String.split(".") do
      [root, context | _] when root in ~w(Axonn Lagrange) -> Map.get(@layers, context)
      _ -> nil
    end
  end

  @doc "One reference per relationship of each resource of `domains`, and one per `many_to_many`'s `through`."
  @spec relationships([module()]) :: [edge()]
  def relationships(domains) do
    for domain <- domains,
        resource <- Ash.Domain.Info.resources(domain),
        relationship <- Ash.Resource.Info.relationships(resource),
        destination <- destinations(relationship) do
      {resource, relationship.name, destination}
    end
  end

  defp destinations(%{type: :many_to_many, destination: destination, through: through}),
    do: [destination, through]

  defp destinations(%{destination: destination}), do: [destination]

  @doc "A function answering a table's layer: its resource's, or `:l1` for a table no resource owns."
  @spec table_layer([module()]) :: (String.t() -> layer() | nil)
  def table_layer(domains) do
    owners =
      for domain <- domains,
          resource <- Ash.Domain.Info.resources(domain),
          Ash.DataLayer.data_layer(resource) == AshPostgres.DataLayer,
          table = AshPostgres.DataLayer.Info.table(resource),
          is_binary(table),
          reduce: %{} do
        acc -> Map.update(acc, table, [resource], &[resource | &1])
      end

    layers = Map.new(owners, fn {table, resources} -> {table, owner_layer(resources)} end)

    fn table -> Map.get(layers, table, :l1) end
  end

  defp owner_layer(resources) do
    resources
    |> Enum.map(&module_layer/1)
    |> Enum.max_by(&Map.get(@rank, &1, 0))
  end

  @doc "One `{table, constraint, referenced_table}` per foreign key in the repo's `public` schema."
  @spec foreign_keys(module()) :: [edge()]
  def foreign_keys(repo) do
    %{rows: rows} =
      repo.query!("""
      SELECT source.relname, foreign_key.conname, target.relname
      FROM pg_constraint foreign_key
      JOIN pg_namespace namespace ON namespace.oid = foreign_key.connamespace
      JOIN pg_class source ON source.oid = foreign_key.conrelid
      JOIN pg_class target ON target.oid = foreign_key.confrelid
      WHERE foreign_key.contype = 'f' AND namespace.nspname = 'public'
      ORDER BY 1, 2
      """)

    Enum.map(rows, fn [table, constraint, referenced] -> {table, constraint, referenced} end)
  end

  @doc """
  The references whose destination's layer ranks above their source's.
  Raises `ArgumentError` naming a source or destination `layer_of` answers
  `nil` for.
  """
  @spec reverse([edge()], (term() -> layer() | nil)) :: [edge()]
  def reverse(references, layer_of) do
    Gatehouse.Graph.reverse(references, &rank!(&1, layer_of))
  end

  @doc """
  The references `ops/ported_references.exs` declares, each with the
  destination it names or its config path names (`platform/FR-043`). Raises naming an
  entry whose path names nothing.
  """
  @spec ported() :: [edge()]
  def ported do
    for {source, name, destination} <- @ported |> Code.eval_file() |> elem(0) do
      {source, name, destination(source, name, destination)}
    end
  end

  defp destination(_source, _name, destination) when is_atom(destination), do: destination

  defp destination(source, name, {app, path}) do
    case get_in(Application.get_all_env(app), path) do
      nil ->
        raise ArgumentError,
              "#{label(source)}.#{name}: #{inspect(app)} #{inspect(path)} names no module"

      destination ->
        destination
    end
  end

  @doc """
  `references` without the `ported` ones: a relationship by its edge, a
  foreign key by its source and destination tables.
  """
  @spec without_ported([edge()], [edge()]) :: [edge()]
  def without_ported(references, ported \\ ported()) do
    Gatehouse.Graph.without_ported(references, ported, &table/1)
  end

  defp table(resource), do: AshPostgres.DataLayer.Info.table(resource)

  @doc "One line per reference: `source.name -> destination`."
  @spec format([edge()]) :: String.t()
  def format(references) do
    Enum.map_join(references, "\n", fn {source, name, destination} ->
      "  #{label(source)}.#{name} -> #{label(destination)}"
    end)
  end

  defp label(node) when is_atom(node), do: inspect(node)
  defp label(node), do: to_string(node)

  defp rank!(node, layer_of) do
    case Map.fetch(@rank, layer_of.(node)) do
      {:ok, rank} ->
        rank

      :error ->
        raise ArgumentError,
              "#{label(node)} has no layer: declare its context in ops/contexts.exs"
    end
  end

  @impl Gatehouse.Graph.Source
  def edges(_root, _graph) do
    for {source, _name, destination} <-
          relationships(Gatehouse.AshCodegen.domains()),
        from = context(source),
        to = context(destination),
        from != to do
      {from, to}
    end
    |> Enum.frequencies()
    |> Enum.map(fn {{from, to}, count} -> {from, to, count} end)
  end

  defp context(module) do
    case Module.split(module) do
      [root, context | _] when root in ~w(Axonn Lagrange) -> context
      _ -> "Axonn"
    end
  end
end
