defmodule Lagrange.Deliverables.Transformers.Check do
  @moduledoc """
  Refuses a deliverables declaration while it compiles (`agents/FR-489`): a
  flow or a deliverable declared twice, and, for a flow named by its
  `Lagrange.Engine.Flow` module, a type the flow never produces or a
  placeholder its start form lacks. A mapping flow's placeholders and a flow
  named only by its registered name are left to `verify!/3` at run time.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Lagrange.Deliverables.Naming
  alias Lagrange.Engine.Flow.Info, as: FlowInfo
  alias Lagrange.Engine.Pipeline.Info
  alias Spark.Dsl.Transformer
  alias Spark.Error.DslError

  @impl Spark.Dsl.Transformer
  def transform(dsl) do
    module = Transformer.get_persisted(dsl, :module)
    flows = Transformer.get_entities(dsl, [:deliverables])

    case Enum.find_value(flows, &duplicate(&1, flows)) || Enum.find_value(flows, &unresolved/1) do
      nil -> :ok
      {flow, message} -> {:error, error(module, flow, message)}
    end
  end

  defp duplicate(flow, flows) do
    cond do
      Enum.count(flows, &(&1.name == flow.name)) > 1 ->
        {flow, "the flow #{inspect(flow.name)} is declared twice"}

      type = duplicate_type(flow.delivers) ->
        {flow, "the flow #{inspect(flow.name)} declares the deliverable #{inspect(type)} twice"}

      true ->
        nil
    end
  end

  defp duplicate_type(delivers) do
    delivers
    |> Enum.frequencies_by(& &1.type)
    |> Enum.find_value(fn {type, count} -> count > 1 && type end)
  end

  defp unresolved(flow) do
    if flow_module?(flow.name) do
      delivers = Enum.map(flow.delivers, &%{type: &1.type, name: &1.name})

      try do
        Lagrange.Deliverables.verify!(
          %{flow.name => delivers},
          %{flow.name => Enum.map(Info.artifacts(flow.name), & &1.name)},
          %{flow.name => placeholders(flow.name, delivers)}
        )

        nil
      rescue
        error in ArgumentError -> {flow, Exception.message(error)}
      end
    end
  end

  defp flow_module?(name) do
    String.starts_with?(Atom.to_string(name), "Elixir.") and
      match?({:module, _}, Code.ensure_compiled(name)) and
      Spark.Dsl.is?(name, Lagrange.Engine.Flow)
  end

  defp placeholders(flow, delivers) do
    if Enum.any?(FlowInfo.all_steps(flow), &(&1.kind == :map)) do
      Enum.flat_map(delivers, &Naming.placeholders(&1.name))
    else
      for field <- (FlowInfo.form(flow) || %{fields: []}).fields, do: to_string(field.name)
    end
  end

  defp error(module, flow, message) do
    DslError.exception(
      module: module,
      path: [:deliverables, :flow, flow.name],
      message: message,
      location: Spark.Dsl.Entity.anno(flow)
    )
  end
end
