defmodule Ops.TestSupport.MeasuredTree do
  @moduledoc """
  The checkout's domain graph and context-export violations, measured once
  per test run and shared by every test that reads the real tree
  (`testing/FR-014`). Fixture trees are measured directly, never through here.
  """

  @doc "`Ops.DomainGraph.measure/1` of `root`, computed once per run."
  def domain_graph(root), do: once({:domain_graph, root})

  @doc "`Ops.ContextExports.violations/2` of `root` against its own declaration, computed once per run."
  def export_violations(root), do: once({:export_violations, root})

  @doc "`Ops.Layers.violations/3` of `root` against its own declaration, computed once per run."
  def layer_violations(root), do: once({:layer_violations, root})

  @doc "Starts a measurement in the background, from a test file's top level, so its first reader finds it done."
  def warm(kind, root), do: Agent.cast(agent(kind), &elem(fetch(&1, {kind, root}), 1))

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

  defp compute({:domain_graph, root}), do: Ops.DomainGraph.measure(root)

  defp compute({:export_violations, root}),
    do: Ops.ContextExports.violations(root, Ops.ContextExports.contexts(root))

  defp compute({:layer_violations, root}),
    do:
      Ops.Layers.violations(root, Ops.Layers.declaration(root), Ops.ContextExports.contexts(root))

  defp agent(kind) do
    case Agent.start(fn -> %{} end, name: Module.concat(__MODULE__, Macro.camelize("#{kind}"))) do
      {:ok, pid} -> pid
      {:error, {:already_started, pid}} -> pid
    end
  end
end
