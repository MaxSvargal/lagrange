defmodule Gatehouse.Graph.Contexts do
  @moduledoc """
  The context declaration: each context's layer, `rank`, `exports` and
  directory, as `{name, opts}` pairs or a map of them. A name is a module or
  a segment under the graph's namespace.
  """

  @doc "`contexts` as a map of name to a map of its options."
  def normalize(contexts), do: Map.new(contexts, fn {name, opts} -> {name, Map.new(opts)} end)

  @doc "The module a context `name` stands for: itself, or `namespace.name`."
  def module(name, _namespace) when is_atom(name), do: name
  def module(name, nil), do: Module.concat([name])
  def module(name, namespace), do: Module.concat(namespace, name)

  @doc """
  The edges of `counts` between two ranked contexts whose target ranks equal
  to or above the source, as `[{from, to, count}]` sorted.
  """
  def upward(counts, ranks) do
    for {{from, to}, count} <- Enum.sort(counts),
        is_map_key(ranks, from) and is_map_key(ranks, to),
        ranks[from] <= ranks[to],
        do: {from, to, count}
  end

  @doc "Each context's listed exports with `extra`'s merged in, unique and sorted."
  def exports(contexts, extra \\ %{}) do
    listed = Map.new(contexts, fn {name, entry} -> {name, entry[:exports] || []} end)

    extra
    |> Enum.reduce(listed, fn {name, modules}, acc ->
      Map.update(acc, name, modules, &(&1 ++ modules))
    end)
    |> Map.new(fn {name, modules} -> {name, modules |> Enum.uniq() |> Enum.sort()} end)
  end

  @doc "The context among `contexts` whose module `module` is or sits under, the longest; `nil` for none."
  def owner(module, contexts, namespace) do
    parts = Module.split(module)

    contexts
    |> Enum.map(&elem(&1, 0))
    |> Enum.filter(&List.starts_with?(parts, Module.split(module(&1, namespace))))
    |> Enum.max_by(&length(Module.split(module(&1, namespace))), fn -> nil end)
  end

  @doc "Each listed export of `contexts` that is not in `named`, sorted."
  def unused(contexts, named) do
    for {_name, entry} <- contexts,
        module <- entry[:exports] || [],
        not MapSet.member?(named, module),
        uniq: true do
      module
    end
    |> Enum.sort()
  end
end
