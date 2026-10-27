defmodule Lagrange.Engine.Pipeline.Dsl.Verifiers.OneProducer do
  @moduledoc "Every artifact type has one author: one role, or one gate (`agents/FR-400`)."
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Engine.Pipeline.Dsl.Gate
  alias Lagrange.Engine.Pipeline.Dsl.StageEntity
  alias Lagrange.Engine.Pipeline.Dsl.Verifiers.Support
  alias Spark.Dsl.Verifier

  @impl Spark.Dsl.Verifier
  def verify(dsl), do: dsl |> errors(:compiled) |> Support.verdict()

  @spec errors(map(), Support.mode()) :: [Spark.Error.DslError.t()]
  def errors(dsl, _mode) do
    stages =
      for %StageEntity{role: role, produces: produces} <- Verifier.get_entities(dsl, [:pipeline]),
          name <- produces,
          do: {name, inspect(role)}

    gates =
      for %Gate{name: gate, produces: produces} <- Verifier.get_entities(dsl, [:gates]),
          name <- produces,
          do: {name, "gate #{inspect(gate)}"}

    (stages ++ gates)
    |> Enum.uniq()
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.filter(fn {_name, producers} -> length(producers) > 1 end)
    |> Enum.map(fn {name, producers} ->
      Support.error(
        dsl,
        [:artifacts, :artifact, name],
        "artifact #{inspect(name)} is produced by #{Enum.join(producers, " and ")}; one role authors a type, the others propose"
      )
    end)
  end
end
