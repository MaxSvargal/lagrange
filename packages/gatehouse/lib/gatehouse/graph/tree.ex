defmodule Gatehouse.Graph.Tree do
  @moduledoc """
  A product's context graph (`verification/FR-067`), the source
  `graph: [root:]` turns on. Each directory under `root:` is a context; a
  file beside them belongs to the directory of its name, else to the
  context named after `namespace:`. Each tree `callers:` names is a caller
  outside every context.

  The edges are each context's references to the other contexts, counted
  per reference, and each file's references to a module the product or a
  framework package defines, counted per file. A name nothing defines, such
  as a registered process, is no module.
  """

  @behaviour Gatehouse.Graph.Source

  alias Gatehouse.Graph.{References, Surface}

  @impl Gatehouse.Graph.Source
  def edges(root, graph) do
    packages = Surface.packages()
    framework = packages |> Surface.modules() |> Surface.namespaces()
    measure(root, graph, framework, Surface.defined(packages))
  end

  @doc """
  The edges of `graph` under `root`, the `framework` namespaces' modules
  among them limited to those `defined` holds.
  """
  def measure(root, graph, framework, defined) do
    namespace = Keyword.fetch!(graph, :namespace)
    tree = Path.join(root, Keyword.fetch!(graph, :root))
    unless File.dir?(tree), do: raise("graph: no #{graph[:root]} under #{root}")

    directories =
      for entry <- File.ls!(tree), File.dir?(Path.join(tree, entry)), do: Macro.camelize(entry)

    owned =
      for path <- files(tree), do: {path, owner(path, tree, directories, inspect(namespace))}

    callers =
      for caller <- graph[:callers] || [],
          path <- files(Path.join(root, caller)),
          do: {path, caller}

    between =
      for {{from, to}, n} <-
            Gatehouse.Graph.measure(owned,
              namespace: namespace,
              nodes: Map.new(directories, &{String.to_atom(&1), &1})
            ),
          do: {from, to, n}

    namespaces = [namespace | framework]

    defined =
      for {path, _} <- owned, module <- References.defined(path), into: defined, do: module

    named = references(owned ++ callers, namespaces, defined)
    Gatehouse.SourceCache.save()
    between ++ for({{from, module}, n} <- Enum.frequencies(named), do: {from, module, n})
  end

  # `{from, module}` for each `defined` module a file names that it does not
  # define itself, `from` the file's context.
  defp references(files, namespaces, defined) do
    for {path, from} <- files,
        own = MapSet.new(References.defined(path)),
        module <-
          path
          |> References.walk(namespaces)
          |> References.full_names(namespaces)
          |> Enum.uniq(),
        MapSet.member?(defined, module) and not MapSet.member?(own, module),
        do: {from, module}
  end

  defp files(dir), do: Path.wildcard(Path.join(dir, "**/*.ex"))

  defp owner(path, tree, directories, label) do
    case path |> Path.relative_to(tree) |> Path.split() do
      [file] ->
        name = file |> Path.rootname() |> Macro.camelize()
        if name in directories, do: name, else: label

      [directory | _] ->
        Macro.camelize(directory)
    end
  end
end
