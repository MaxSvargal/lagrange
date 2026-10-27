defmodule Lagrange.Engine.Flow.Dsl.Transformers.BuildSteps do
  @moduledoc """
  Builds the steps of `agents/FR-461`: a pipeline's stages as `:step` steps,
  or a `flow` section's steps with their executors and successors settled.
  A flow's steps become its stages and roles, each role carrying its step's
  words (`agents/FR-473`), each step reads the earlier steps its `inputs`
  name, every earlier one by default (`agents/FR-478`), and a flow declaring no route
  gets one named after it that starts at its first step.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Lagrange.Engine.Flow.Dsl.Retire
  alias Lagrange.Engine.Flow.Step
  alias Lagrange.Engine.Pipeline.Dsl.RetiredStage
  alias Lagrange.Engine.Pipeline.Dsl.Role
  alias Lagrange.Engine.Pipeline.Dsl.Route
  alias Lagrange.Engine.Pipeline.Stage
  alias Spark.Dsl.Transformer

  @impl Spark.Dsl.Transformer
  def after?(Lagrange.Engine.Pipeline.Dsl.Transformers.BuildStages), do: true
  def after?(_transformer), do: false

  @impl Spark.Dsl.Transformer
  def before?(Lagrange.Engine.Pipeline.Dsl.Transformers.Check), do: true
  def before?(_transformer), do: false

  @impl Spark.Dsl.Transformer
  def transform(dsl) do
    case Transformer.get_entities(dsl, [:flow]) do
      [] -> {:ok, from_stages(dsl)}
      declared -> native(dsl, declared)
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
    {retired, declared} = Enum.split_with(declared, &match?(%Retire{}, &1))
    steps = settle(declared)
    all = Enum.flat_map(steps, &[&1 | &1.steps])

    dsl =
      dsl
      |> Transformer.persist(:flow_steps, steps)
      |> Transformer.persist(:flow_retired, retired)
      |> Transformer.persist(:flow_native?, true)
      |> Transformer.persist(:stages, Enum.map(all, &stage/1))
      |> add_former_names(all, retired)

    with {:ok, dsl} <- add_roles(dsl, all), do: {:ok, add_route(dsl, steps)}
  end

  defp settle(declared) do
    names = Enum.map(declared, & &1.name)
    following = Enum.zip(names, Enum.drop(names, 1) ++ [:complete]) |> Map.new()

    for {step, index} <- Enum.with_index(declared) do
      inputs = step.inputs || Enum.take(names, index)

      %{
        step
        | role: step.name,
          executor: executor(step),
          inputs: inputs,
          next: step.next || if(step.kind == :branch, do: nil, else: following[step.name]),
          steps:
            for(
              child <- step.steps,
              do: %{
                child
                | role: child.name,
                  executor: executor(child),
                  inputs: child.inputs || inputs
              }
            )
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

  defp add_former_names(dsl, steps, retired) do
    former =
      for(step <- steps, name <- step.was, do: {name, step.name}) ++
        for %Retire{name: name, resume_at: resume_at} <- retired, do: {name, resume_at}

    Enum.reduce(former, dsl, fn {name, reads_as}, dsl ->
      Transformer.add_entity(dsl, [:pipeline], %RetiredStage{name: name, reads_as: reads_as},
        type: :append
      )
    end)
  end

  defp add_roles(dsl, steps) do
    declared = MapSet.new(Transformer.get_entities(dsl, [:roles]), &Map.get(&1, :name))

    {named, rest} =
      steps |> Enum.uniq_by(& &1.name) |> Enum.split_with(&MapSet.member?(declared, &1.name))

    case Enum.filter(named, &words?/1) do
      [] -> {:ok, Enum.reduce(rest, dsl, &add_role/2)}
      [step | _] -> {:error, declared_twice(dsl, step)}
    end
  end

  defp add_role(step, dsl) do
    Transformer.add_entity(
      dsl,
      [:roles],
      %Role{
        name: step.name,
        label: step.label || label(step.name),
        description: step.description || "",
        shared?: step.shared? or not words?(step),
        implemented_by: :step
      },
      type: :append
    )
  end

  defp words?(%Step{label: label, description: description}),
    do: label != nil or description != nil

  defp declared_twice(dsl, step) do
    Spark.Error.DslError.exception(
      module: Transformer.get_persisted(dsl, :module),
      path: [:flow, step.kind, step.name],
      message:
        "step #{inspect(step.name)} declares its words and has a `roles` entry; " <>
          "keep the words on the step and drop the entry"
    )
  end

  defp label(name) do
    name |> to_string() |> String.replace("_", " ") |> String.capitalize()
  end

  defp add_route(dsl, [first | _]) do
    name = Transformer.get_option(dsl, [:identity], :pipeline_name)

    if name && Transformer.get_entities(dsl, [:routes]) == [] do
      Transformer.add_entity(dsl, [:routes], %Route{name: name, start: first.name}, type: :append)
    else
      dsl
    end
  end
end
