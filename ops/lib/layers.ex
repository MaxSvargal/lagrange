defmodule Ops.Layers do
  @moduledoc """
  The layer of every lib file and the references that cross layers the
  wrong way (`platform/FR-024`, `platform/FR-025`), read from `ops/layers.exs`.
  A product may name a module a context exports or one whose tier is public or
  extension; a package module with no moduledoc is a violation (`platform/FR-060`).
  """

  @globs [
    "apps/*/lib/**/*.{ex,heex}",
    "packages/*/lib/**/*.{ex,heex}"
  ]
  @web [:AxonnWeb, :AxonnAdminWeb, :LagrangeWeb, :LagrangeAdminWeb]
  @roots [:Axonn, :Lagrange | @web]
  @rules [
    private: [product: [:framework, :platform, :capability]],
    upward: [
      capability: [:product],
      framework: [:product, :capability],
      platform: [:product, :capability],
      platform_client: [:product, :capability, :framework, :platform],
      tenant_runtime: [:product, :capability, :framework, :platform, :platform_client],
      library: [:product, :capability, :framework, :platform, :tenant_runtime, :platform_client]
    ]
  ]

  def declaration(root), do: root |> Path.join("ops/layers.exs") |> Code.eval_file() |> elem(0)

  def files(root) do
    @globs
    |> Enum.flat_map(&Path.wildcard(Path.join(root, &1)))
    |> Enum.map(&Path.relative_to(&1, root))
    |> Enum.sort()
  end

  def layer(file, declaration), do: Gatehouse.Graph.Layers.layer(file, declaration[:layers])

  @doc "The layer of `file` and, for a product file, the product's name."
  def owner(file, declaration), do: Gatehouse.Graph.Layers.owner(file, declaration[:layers])

  def measure(root, declaration),
    do: Gatehouse.Graph.Layers.measure(root, files(root), declaration[:layers])

  def references(path) do
    own = Gatehouse.SourceCache.fetch(__MODULE__, :references, path, &web_references/1)

    names =
      path
      |> Gatehouse.Graph.References.walk(Lagrange)
      |> Gatehouse.Graph.References.full_names(Lagrange)

    Enum.uniq(names ++ own)
  end

  defp web_references(source) do
    ast = Code.string_to_quoted!(source)

    {_, aliases} =
      Macro.prewalk(ast, %{}, fn
        {:alias, _, [{:__aliases__, _, [h | _] = parts} | _]} = node, acc when h in @roots ->
          {node, Map.put(acc, List.last(parts), parts)}

        node, acc ->
          {node, acc}
      end)

    {_, found} =
      Macro.prewalk(ast, [], fn
        {:__aliases__, _, [h | _] = parts} = node, acc when h in @web ->
          {node, [Module.concat(parts) | acc]}

        {:__aliases__, _, [h, _ | _] = parts} = node, acc when is_map_key(aliases, h) ->
          [_ | rest] = parts
          {node, [Module.concat(Map.fetch!(aliases, h) ++ rest) | acc]}

        node, acc ->
          {node, acc}
      end)

    found
  end

  @doc """
  The violations of `root`'s lib files. With `from:`, a list of path prefixes,
  only the violations of the files under them: every file is still read for
  what it defines and exports, but only those files for what they name.
  """
  def violations(root, declaration, contexts, opts \\ []) do
    Gatehouse.SourceCache.memoized(fn memo ->
      measure_violations(root, declaration, contexts, memo, opts[:from])
    end)
  end

  defp measure_violations(root, declaration, contexts, memo, from) do
    files = root |> files() |> Enum.filter(&String.ends_with?(&1, ".ex"))
    from? = fn file -> from == nil or String.starts_with?(file, from) end

    parsed =
      files
      |> Task.async_stream(
        fn file ->
          Gatehouse.SourceCache.memoized(memo, fn ->
            path = Path.join(root, file)

            {file, Gatehouse.Graph.References.defined(path),
             if(from?.(file), do: references(path), else: []),
             Gatehouse.Graph.References.tiers(path)}
          end)
        end,
        timeout: :infinity
      )
      |> Enum.map(fn {:ok, row} -> row end)

    defined =
      for {file, modules, _, _} <- parsed,
          module <- modules,
          into: %{},
          do: {module, {owner(file, declaration), file}}

    exported =
      MapSet.new(
        for({_name, entry} <- contexts, module <- entry[:exports] || [], do: module) ++
          Enum.flat_map(domains(root, files), fn {domain, resources} -> [domain | resources] end)
      )

    tiers = for {_, _, _, tiers} <- parsed, reduce: %{}, do: (acc -> Map.merge(acc, tiers))
    public? = &(MapSet.member?(exported, &1) or tiers[&1] in [:public, :extension])

    references =
      for {file, _, references, _} <- parsed,
          from = owner(file, declaration),
          module <- references -- reached(declaration, file),
          {to, to_file} = Map.get(defined, module, {nil, nil}),
          kind =
            kind(from, to, public?.(module)) ||
              incubating_kind(from, to, file, to_file, public?.(module), declaration),
          kind != nil,
          uniq: true do
        {kind, file, module}
      end

    undocumented =
      for {"packages/" <> _ = file, _, _, tiers} <- parsed,
          String.contains?(file, "/lib/"),
          {module, :undocumented} <- tiers,
          do: {:undocumented, file, module}

    unfit =
      for {dir, problem} <-
            Gatehouse.Graph.Layers.incubating_problems(
              root,
              declaration[:incubating] || %{},
              declaration[:layers]
            ),
          do: {:incubating_package, dir, problem}

    (references ++ undocumented ++ unfit)
    |> Enum.filter(fn {_kind, file, _} -> from?.(file) end)
    |> Enum.sort()
    |> tap(fn _ -> Gatehouse.SourceCache.save() end)
  end

  @doc "The modules `file` names by a `reaches` row, which no dependency of its package defines."
  def reached(declaration, file) do
    {modules, _reason} = declaration |> Map.get(:reaches, %{}) |> Map.get(file, {[], nil})
    modules
  end

  @doc "The facade each module under `root`'s lib trees names beside its tier."
  def facades(root) do
    for file <- files(root),
        String.ends_with?(file, ".ex"),
        pair <- Gatehouse.Graph.References.facades(Path.join(root, file)),
        into: %{},
        do: pair
  end

  @doc "What to write instead of `violation`, or nil."
  def fix({:undocumented, _, _}, _facades),
    do: "write a @moduledoc, with tier: :extension or tier: :internal where it is not public"

  def fix({:private, _, module}, facades),
    do: if(facade = facades[module], do: "use #{inspect(facade)}")

  def fix(_violation, _facades), do: nil

  @doc "Each `Ash.Domain` under `files` with the resources its `resources` block lists, read from source."
  def domains(root, files) do
    for file <- files,
        domain <-
          Gatehouse.SourceCache.fetch(__MODULE__, :domains, Path.join(root, file), &domains/1),
        do: domain
  end

  defp domains(source) do
    for {:defmodule, _, [{:__aliases__, _, parts}, [do: body]]} <- modules(source),
        domain?(body),
        do: {Module.concat(parts), resources(body)}
  end

  defp modules(source) do
    {_, found} =
      source
      |> Code.string_to_quoted!()
      |> Macro.prewalk([], fn
        {:defmodule, _, _} = node, acc -> {node, [node | acc]}
        node, acc -> {node, acc}
      end)

    found
  end

  defp domain?(body) do
    body
    |> statements()
    |> Enum.any?(&match?({:use, _, [{:__aliases__, _, [:Ash, :Domain]} | _]}, &1))
  end

  defp resources(body) do
    for {:resources, _, [[do: block]]} <- statements(body),
        {:resource, _, [{:__aliases__, _, parts} | _]} <- statements(block),
        do: Module.concat(parts)
  end

  defp statements({:__block__, _, list}), do: list
  defp statements(single), do: [single]

  defp incubating_kind({:product, key} = from, from, file, to_file, public?, declaration) do
    incubating = declaration[:incubating] || %{}

    if incubating |> Map.values() |> Enum.member?(key),
      do: Gatehouse.Graph.Layers.incubating_kind(file, to_file, public?, incubating)
  end

  defp incubating_kind(_from, _to, _file, _to_file, _public?, _declaration), do: nil

  defp kind(from, to, public?), do: Gatehouse.Graph.Layers.kind(from, to, public?, @rules)
end
