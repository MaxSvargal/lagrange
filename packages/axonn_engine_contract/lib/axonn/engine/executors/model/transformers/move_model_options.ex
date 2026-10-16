defmodule Axonn.Engine.Executors.Model.Transformers.MoveModelOptions do
  @moduledoc """
  Copies each live role's model options, and a model step's, into the
  `model` section unless it declares that role's `role_options` itself
  (`agents/FR-461/S2`).
  """
  use Spark.Dsl.Transformer

  alias Axonn.Engine.Executors.Model.RoleOptions
  alias Axonn.Engine.Flow.Step
  alias Axonn.Engine.Pipeline.Dsl.Role
  alias Spark.Dsl.Transformer

  @impl Spark.Dsl.Transformer
  def transform(dsl) do
    declared = MapSet.new(Transformer.get_entities(dsl, [:model]), & &1.role)

    roles =
      for %Role{retired?: false} = role <- Transformer.get_entities(dsl, [:roles]),
          do: {role.name, role}

    steps =
      for %Step{kind: :step, executor: executor} = step <- Transformer.get_entities(dsl, [:flow]),
          executor in [nil, :model],
          do: {step.name, step}

    (steps ++ roles)
    |> Enum.reject(fn {name, _source} -> MapSet.member?(declared, name) end)
    |> Enum.uniq_by(&elem(&1, 0))
    |> Enum.reduce({:ok, dsl}, fn {name, source}, {:ok, dsl} ->
      {:ok, Transformer.add_entity(dsl, [:model], options(name, source), type: :append)}
    end)
  end

  defp options(name, source) do
    Enum.reduce(Step.model_options(), %RoleOptions{role: name}, fn key, options ->
      case Map.get(source, key) do
        nil -> options
        value -> Map.put(options, key, value)
      end
    end)
  end
end
