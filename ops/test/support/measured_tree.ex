defmodule Ops.TestSupport.MeasuredTree do
  @moduledoc """
  The checkout's domain graph and layer violations, measured once
  per test run and shared by every test that reads the real tree
  (`testing/FR-014`). Fixture trees are measured directly, never through here.
  """

  @package_roots ~w(
    packages/lagrange_engine/lib/lagrange
    packages/lagrange_billing/lib/lagrange
    packages/lagrange_model_access/lib/lagrange
    packages/lagrange_observability/lib/lagrange
  )

  @doc """
  `%{{from, to} => count}` over the context packages' `lib/lagrange` trees of
  `root`, a directory per context, computed once per run.
  """
  def domain_graph(root), do: once({:domain_graph, root, []})

  @doc "`ops/contexts.exs` of `root`."
  def contexts(root), do: root |> Path.join("ops/contexts.exs") |> Code.eval_file() |> elem(0)

  @doc "`Ops.Layers.violations/4` of `root` against its own declaration with `opts`, computed once per run."
  def layer_violations(root, opts \\ []), do: once({:layer_violations, root, opts})

  @doc "Starts a measurement in the background, from a test file's top level, so its first reader finds it done."
  def warm(kind, root, opts \\ []),
    do: Agent.cast(agent(kind), &elem(fetch(&1, {kind, root, opts}), 1))

  defp once(key) do
    case :persistent_term.get({__MODULE__, key}, :none) do
      :none -> Agent.get_and_update(agent(elem(key, 0)), &fetch(&1, key), :infinity)
      value -> value
    end
  end

  defp fetch(values, key) do
    case values do
      %{^key => value} ->
        {value, values}

      _ ->
        value = compute(key)
        :persistent_term.put({__MODULE__, key}, value)
        {value, Map.put(values, key, value)}
    end
  end

  defp compute({:domain_graph, root, []}) do
    trees = for tree <- @package_roots, do: {tree, directories(Path.join(root, tree))}
    test_kit = Gatehouse.Config.section(:source_rules)[:exclude]

    owned =
      for {tree, directories} <- trees,
          path <- Path.wildcard(Path.join([root, tree, "**/*.ex"])),
          not Enum.any?(test_kit, &Regex.match?(&1, path)),
          do: {path, owner(Path.relative_to(path, Path.join(root, tree)), directories)}

    nodes =
      for {tree, directories} <- trees,
          directory <- directories,
          not Enum.any?(test_kit, &Regex.match?(&1, Path.join(tree, directory) <> "/")),
          into: %{},
          do: {String.to_atom(Macro.camelize(directory)), Macro.camelize(directory)}

    Gatehouse.Graph.measure(owned, namespace: Lagrange, nodes: nodes)
  end

  defp compute({:layer_violations, root, opts}),
    do: Ops.Layers.violations(root, Ops.Layers.declaration(root), contexts(root), opts)

  defp directories(tree) do
    unless File.dir?(tree), do: raise("no #{tree}")
    for entry <- File.ls!(tree), File.dir?(Path.join(tree, entry)), do: entry
  end

  defp owner(relative, directories) do
    case Path.split(relative) do
      [file] ->
        if Path.rootname(file) in directories,
          do: Macro.camelize(Path.rootname(file)),
          else: "Lagrange"

      [directory | _] ->
        Macro.camelize(directory)
    end
  end

  defp agent(kind) do
    case Agent.start(fn -> %{} end, name: Module.concat(__MODULE__, Macro.camelize("#{kind}"))) do
      {:ok, pid} -> pid
      {:error, {:already_started, pid}} -> pid
    end
  end
end
