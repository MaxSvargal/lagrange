defmodule Ops.MigrationLayers do
  @moduledoc """
  The project each migration's statements change the tables of
  (`platform/FR-047`), and the check of each layer's migrations.
  """

  @behaviour Gatehouse.Graph.Source

  @compile {:no_warn_undefined, AshPostgres.DataLayer.Info}

  @layers [
    platform: "packages/axonn_platform",
    model_access: "packages/axonn_model_access",
    engine: "packages/axonn_engine",
    product: "apps/axonn"
  ]

  @migrated_by [{:product, "packages/axonn_observability"}]

  @infrastructure %{
    "oban_jobs" => :platform,
    "oban_peers" => :platform,
    "oban_producers" => :platform,
    "schema_migrations" => :platform
  }

  @historical_prefixes [
    {"sandbox_", :product},
    {"agent_", :engine}
  ]

  @historical %{
    "schema_rollouts" => :platform,
    "gating_counters" => :platform,
    "tenant_rollout_states" => :platform,
    "tenant_notes" => :platform,
    "design_gallery_settings" => :product,
    "blueprint_listings" => :product,
    "reply_suggestions" => :engine
  }

  @whole %{
    20_261_015_014_614 => :engine,
    20_260_925_120_000 => :platform,
    20_261_016_120_000 => :product,
    20_261_016_182_700 => :platform,
    20_261_017_010_000 => :product,
    20_261_023_090_001 => :product,
    20_261_025_062_336 => :engine
  }

  @ported_keys %{
    "agent_threads_project_id_fkey" => :product,
    "agent_project_plans_project_id_fkey" => :product,
    "assets_project_id_fkey" => :product
  }

  @doc "Each layer and its project's directory, lowest first."
  def layers, do: @layers

  @doc """
  The foreign keys of a ported reference (`platform/FR-043`), each with the
  project whose table it references, which adds it.
  """
  def ported_keys, do: @ported_keys

  @doc """
  Each migration under `root` that changes a table of a project other than
  its own, with the projects it changes.
  """
  def misplaced(root, owners \\ owners()) do
    for {layer, dir} <- @layers,
        path <- Path.wildcard(Path.join([root, dir, "priv/repo/migrations/*.exs"])),
        plan = plan(path, owners),
        not (plan.kind == :move and plan.layer == layer),
        do: %{file: Path.relative_to(path, root), layer: layer, changes: changes(plan)}
  end

  defp changes(%{kind: :move, layer: layer}), do: [layer]
  defp changes(%{kind: :split, parts: parts}), do: Enum.map(parts, & &1.layer)
  defp changes(%{unknown: unknown}), do: {:unclassified, unknown}

  def owners do
    domains =
      [:axonn, :axonn_platform, :axonn_engine, :axonn_model_access]
      |> Enum.flat_map(&Application.get_env(&1, :ash_domains, []))
      |> Enum.uniq()

    for domain <- domains,
        resource <- Ash.Domain.Info.resources(domain),
        Ash.DataLayer.data_layer(resource) == AshPostgres.DataLayer,
        AshPostgres.DataLayer.Info.migrate?(resource),
        table = AshPostgres.DataLayer.Info.table(resource),
        into: %{} do
      {table, layer_of(resource)}
    end
    |> Map.merge(@infrastructure)
    |> Map.merge(@historical, fn _table, current, _old -> current end)
  end

  def owner(owners, table) do
    case Map.fetch(owners, table) do
      {:ok, layer} ->
        layer

      :error ->
        Enum.find_value(@historical_prefixes, {:unowned, table}, fn {prefix, layer} ->
          if String.starts_with?(table, prefix), do: layer
        end)
    end
  end

  defp layer_of(resource) do
    source = to_string(resource.__info__(:compile)[:source])

    Enum.find_value(@layers ++ @migrated_by, fn {layer, dir} ->
      if String.contains?(source, "/" <> dir <> "/"), do: layer
    end) || raise "no layer for #{inspect(resource)} at #{source}"
  end

  def plan(path, owners) do
    text = File.read!(path)
    [version | _] = String.split(Path.basename(path), "_")
    version = String.to_integer(version)

    case Map.fetch(@whole, version) do
      {:ok, layer} ->
        %{path: path, version: version, kind: :move, layer: layer, unknown: []}

      :error ->
        parsed = parse(text)
        classify(%{path: path, version: version, text: text, parsed: parsed}, owners)
    end
  end

  # -- parsing ----------------------------------------------------------------

  defdelegate parse(text), to: Gatehouse.Graph.Migrations

  # -- classification ---------------------------------------------------------

  def classify(m, owners) do
    helpers =
      Map.new(for d <- m.parsed.defs, d.name not in [:up, :down, :change], do: {d.name, d})

    sections =
      for d <- m.parsed.defs, d.kind == :def, d.name in [:up, :down, :change] do
        stmts = Enum.map(d.body, &statement(&1, helpers, m.parsed, owners))
        {d.name, d, stmts}
      end

    unknown =
      for {_name, _d, stmts} <- sections, s <- stmts, s.layers == :unknown, do: s.reason

    layers =
      sections
      |> Enum.flat_map(fn {_, _, stmts} -> stmts end)
      |> Enum.flat_map(fn s -> if is_list(s.layers), do: s.layers, else: [] end)
      |> Enum.uniq()

    cond do
      unknown != [] ->
        Map.merge(m, %{kind: :unclassified, unknown: unknown, sections: sections})

      layers == [] ->
        Map.merge(m, %{kind: :unclassified, unknown: [:no_tables], sections: sections})

      length(layers) == 1 ->
        Map.merge(m, %{
          kind: :move,
          layer: List.first(layers) || :product,
          unknown: [],
          sections: sections
        })

      Enum.any?(sections, fn {_, _, stmts} -> Enum.any?(stmts, &(length(&1.layers) > 1)) end) ->
        Map.merge(m, %{kind: :unclassified, unknown: [:mixed_statement], sections: sections})

      true ->
        order = Keyword.keys(@layers)
        parts = for l <- order, l in layers, do: %{layer: l}
        Map.merge(m, %{kind: :split, parts: parts, unknown: [], sections: sections})
    end
  end

  defp statement(node, helpers, parsed, owners) do
    {_, strings} =
      Macro.prewalk(node, [], fn
        s, acc when is_binary(s) -> {s, [s | acc]}
        n, acc -> {n, acc}
      end)

    text = Enum.join(strings, " ")

    case Enum.find(@ported_keys, fn {name, _layer} -> String.contains?(text, name) end) do
      {_name, layer} -> %{node: node, layers: [layer], tables: []}
      nil -> table_statement(node, helpers, parsed, owners)
    end
  end

  defp table_statement(node, helpers, parsed, owners) do
    tables = tables(node, helpers, parsed, MapSet.new(), owners)

    case tables do
      {:unknown, reason} ->
        %{node: node, layers: :unknown, reason: reason}

      tables ->
        tables =
          tables
          |> Enum.reject(&match?({:dml, t} when is_map_key(@infrastructure, t), &1))
          |> Enum.map(fn
            {:dml, t} -> t
            t -> index_table(t, owners)
          end)

        layers =
          tables
          |> Enum.map(&owner(owners, &1))
          |> Enum.uniq()

        case Enum.find(layers, &match?({:unowned, _}, &1)) do
          nil -> %{node: node, layers: layers, tables: tables}
          {:unowned, t} -> %{node: node, layers: :unknown, reason: {:unowned, t}}
        end
    end
  end

  defp index_table({:index, name}, owners) do
    owners
    |> Map.keys()
    |> Enum.filter(&String.starts_with?(name, &1 <> "_"))
    |> Enum.max_by(&String.length/1, fn -> {:index, name} end)
  end

  defp index_table(table, _owners), do: table

  @table_calls [:table, :index, :unique_index, :constraint]

  defp table_name?(s, owners) do
    Regex.match?(~r/^[a-z][a-z0-9_]*$/, s) and
      (Map.has_key?(owners, s) or
         Enum.any?(@historical_prefixes, fn {prefix, _} -> String.starts_with?(s, prefix) end))
  end

  defp tables(node, helpers, parsed, seen, owners) do
    {_, acc} =
      Macro.prewalk(node, [], fn
        {{:., _, [{:__aliases__, _, [:Oban | _]}, _]}, _, _} = n, acc ->
          {n, ["oban_jobs" | acc]}

        {:@, _, [{name, _, ctx}]} = n, acc when is_atom(ctx) ->
          case Map.fetch(parsed.attributes, name) do
            {:ok, value} ->
              case tables(value, helpers, parsed, seen, owners) do
                {:unknown, _} = u -> {n, [u | acc]}
                found -> {n, found ++ acc}
              end

            :error ->
              {n, acc}
          end

        {:sigil_w, _, [{:<<>>, _, [words]} | _]} = n, acc when is_binary(words) ->
          {n, Enum.filter(String.split(words), &table_name?(&1, owners)) ++ acc}

        {call, _, [name | _]} = n, acc when call in @table_calls ->
          {n, [literal(name) | acc]}

        {:__literal__, _, [s]} = n, acc when is_binary(s) ->
          named = if table_name?(s, owners), do: [s], else: []
          {n, named ++ sql_tables(s) ++ acc}

        {:<<>>, _, parts} = n, acc ->
          text = Enum.map_join(parts, fn p -> if is_binary(p), do: p, else: " ? " end)
          {n, sql_tables(text) ++ acc}

        {name, _, args} = n, acc when is_atom(name) and is_list(args) ->
          case Map.fetch(helpers, name) do
            {:ok, d} ->
              if MapSet.member?(seen, name) do
                {n, acc}
              else
                case tables(d.body, helpers, parsed, MapSet.put(seen, name), owners) do
                  {:unknown, _} = u -> {n, [u | acc]}
                  found -> {n, found ++ acc}
                end
              end

            :error ->
              {n, acc}
          end

        n, acc ->
          {n, acc}
      end)

    case Enum.find(acc, &match?({:unknown, _}, &1)) do
      nil -> acc |> Enum.reject(&is_nil/1) |> Enum.uniq()
      u -> u
    end
  end

  defp literal({:__literal__, _, [v]}), do: to_string(v)
  defp literal(v) when is_atom(v) or is_binary(v), do: to_string(v)
  defp literal(other), do: {:unknown, {:dynamic_table, Macro.to_string(other)}}

  defp sql_tables(s), do: Gatehouse.Graph.Migrations.sql_tables(s)

  @impl Gatehouse.Graph.Source
  def edges(root, _graph) do
    for %{layer: from, changes: changes} <- misplaced(root),
        is_list(changes),
        to <- changes,
        to != from do
      {from, to}
    end
    |> Enum.frequencies()
    |> Enum.map(fn {{from, to}, count} -> {from, to, count} end)
  end
end
