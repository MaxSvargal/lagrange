defmodule Ops.Layers do
  @moduledoc """
  The layer of every lib file and the references that cross layers the
  wrong way (`platform/FR-024`, `platform/FR-025`), read from `ops/layers.exs`.
  """

  @globs [
    "apps/*/lib/**/*.{ex,heex}",
    "packages/*/lib/**/*.{ex,heex}",
    "packages/*/lib/**/*.{ex,heex}"
  ]
  @roots [:Axonn, :AxonnWeb, :AxonnAdminWeb]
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
    Enum.uniq(Ops.ContextExports.references(path) ++ own)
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
        {:__aliases__, _, [h | _] = parts} = node, acc when h in [:AxonnWeb, :AxonnAdminWeb] ->
          {node, [Module.concat(parts) | acc]}

        {:__aliases__, _, [h, _ | _] = parts} = node, acc when is_map_key(aliases, h) ->
          [_ | rest] = parts
          {node, [Module.concat(Map.fetch!(aliases, h) ++ rest) | acc]}

        node, acc ->
          {node, acc}
      end)

    found
  end

  def violations(root, declaration, contexts) do
    files = root |> files() |> Enum.filter(&String.ends_with?(&1, ".ex"))

    parsed =
      files
      |> Task.async_stream(
        fn file ->
          path = Path.join(root, file)
          {file, Ops.ContextExports.defined(path), references(path)}
        end,
        timeout: :infinity
      )
      |> Enum.map(fn {:ok, row} -> row end)

    defined =
      for {file, modules, _} <- parsed,
          module <- modules,
          into: %{},
          do: {module, owner(file, declaration)}

    exported =
      for {_name, modules} <- Ops.ContextExports.exports(contexts, domains(root, files)),
          module <- modules,
          into: MapSet.new(declaration[:public] || []),
          do: module

    for {file, _, references} <- parsed,
        from = owner(file, declaration),
        module <- references,
        kind = kind(from, Map.get(defined, module), MapSet.member?(exported, module)),
        kind != nil,
        uniq: true do
      {kind, file, module}
    end
    |> Enum.sort()
    |> tap(fn _ -> Gatehouse.SourceCache.save() end)
  end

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

  defp kind(from, to, public?), do: Gatehouse.Graph.Layers.kind(from, to, public?, @rules)
end
