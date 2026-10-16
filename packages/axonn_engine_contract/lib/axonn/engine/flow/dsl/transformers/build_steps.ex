defmodule Axonn.Engine.Flow.Dsl.Transformers.BuildSteps do
  @moduledoc """
  Builds the steps of `agents/FR-461`: a pipeline's stages as `:step` steps,
  or a `flow` section's steps with their executors and successors settled.
  A flow's steps become its stages and roles, and a flow declaring no route
  gets one named after it that starts at its first step.
  """
  use Spark.Dsl.Transformer

  alias Axonn.Engine.Flow.Step
  alias Axonn.Engine.Pipeline.Dsl.Role
  alias Axonn.Engine.Pipeline.Dsl.Route
  alias Axonn.Engine.Pipeline.Stage
  alias Spark.Dsl.Transformer

  @impl Spark.Dsl.Transformer
  def after?(Axonn.Engine.Pipeline.Dsl.Transformers.BuildStages), do: true
  def after?(_transformer), do: false

  @impl Spark.Dsl.Transformer
  def before?(Axonn.Engine.Pipeline.Dsl.Transformers.Check), do: true
  def before?(_transformer), do: false

  @impl Spark.Dsl.Transformer
  def transform(dsl) do
    case Transformer.get_entities(dsl, [:flow]) do
      [] -> {:ok, from_stages(dsl)}
      declared -> {:ok, native(dsl, declared)}
    end
  end

  defp from_stages(dsl) do
    steps =
      for %Stage{} = stage <- Transformer.get_persisted(dsl, :stages, []) do
        %Step{
          name: stage.role,
          kind: :step,
          role: stage.role,
          pass: stage.pass,
          executor: stage.executor,
          next: stage.next
        }
      end

    dsl
    |> Transformer.persist(:flow_steps, steps)
    |> Transformer.persist(:flow_native?, false)
  end

  defp native(dsl, declared) do
    steps = settle(declared)
    all = Enum.flat_map(steps, &[&1 | &1.steps])

    dsl
    |> Transformer.persist(:flow_steps, steps)
    |> Transformer.persist(:flow_native?, true)
    |> Transformer.persist(:stages, Enum.map(all, &stage/1))
    |> add_roles(all)
    |> add_route(steps)
  end

  defp settle(declared) do
    names = Enum.map(declared, & &1.name)
    following = Enum.zip(names, Enum.drop(names, 1) ++ [:complete]) |> Map.new()

    for step <- declared do
      %{
        step
        | role: step.name,
          executor: executor(step),
          next: step.next || if(step.kind == :branch, do: nil, else: following[step.name]),
          steps: for(child <- step.steps, do: %{child | role: child.name, executor: executor(child)})
      }
    end
  end

  defp executor(%Step{kind: :step, executor: nil, run: module}) when not is_nil(module),
    do: {:run, module}

  defp executor(%Step{kind: :step, executor: nil}), do: :model
  defp executor(%Step{kind: :step, executor: executor}), do: executor
  defp executor(%Step{kind: :flow, flow: module}), do: {:flow, module}
  defp executor(%Step{kind: kind}), do: kind

  defp stage(%Step{} = step) do
    %Stage{
      role: step.name,
      next: edge(step.next),
      executor: step.executor
    }
  end

  defp edge(nil), do: :complete
  defp edge(:complete), do: :complete
  defp edge(name), do: {:role, name}

  defp add_roles(dsl, steps) do
    declared = MapSet.new(Transformer.get_entities(dsl, [:roles]), &Map.get(&1, :name))

    steps
    |> Enum.reject(&MapSet.member?(declared, &1.name))
    |> Enum.uniq_by(& &1.name)
    |> Enum.reduce(dsl, fn step, dsl ->
      Transformer.add_entity(
        dsl,
        [:roles],
        %Role{
          name: step.name,
          label: label(step.name),
          description: "A step of a flow that declares no words of its own for it.",
          shared?: true,
          not_implemented: "a flow step runs the body its flow declares"
        },
        type: :append
      )
    end)
  end

  defp label(name) do
    (name |> to_string() |> String.replace("_", " ") |> String.capitalize()) <> " step"
  end

  defp add_route(dsl, [first | _]) do
    name = Transformer.get_option(dsl, [:identity], :pipeline_name)

    if name && Transformer.get_entities(dsl, [:routes]) == [] do
      Transformer.add_entity(dsl, [:routes], %Route{name: name, start: first.name},
        type: :append
      )
    else
      dsl
    end
  end
end
