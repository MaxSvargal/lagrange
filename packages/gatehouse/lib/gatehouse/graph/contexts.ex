defmodule Gatehouse.Graph.Contexts do
  @moduledoc """
  The context declaration: each context's layer, `rank`, `exports` and
  directory, as `{name, opts}` pairs or a map of them, written in `.gatehouse.exs`
  or in the file it names (`platform/FR-091`). A name is a module or a segment
  under the graph's namespace, or under each of a list of them.
  """

  @doc "The contexts `declared` holds: itself, or the file it names under `root`; `[]` for `nil`."
  def load(_root, nil), do: []

  def load(root, path) when is_binary(path),
    do: root |> Path.join(path) |> Code.eval_file() |> elem(0)

  def load(_root, contexts), do: contexts

  @doc "`contexts` as a map of name to a map of its options."
  def normalize(contexts), do: Map.new(contexts, fn {name, opts} -> {name, Map.new(opts)} end)

  @doc """
  The module a context `name` stands for: itself, or `namespace.name`, the
  first namespace of a list; the context named after `namespace` stands
  for `namespace`.
  """
  def module(name, _namespace) when is_atom(name), do: name
  def module(name, [namespace | _]), do: module(name, namespace)
  def module(name, nil), do: Module.concat([name])

  def module(name, namespace),
    do: if(inspect(namespace) == name, do: namespace, else: Module.concat(namespace, name))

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

    for {name, _} <- contexts,
        prefix <- Enum.map(List.wrap(namespace || [nil]), &Module.split(module(name, &1))),
        List.starts_with?(parts, prefix) do
      {name, length(prefix)}
    end
    |> Enum.max_by(&elem(&1, 1), fn -> {nil, 0} end)
    |> elem(0)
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
