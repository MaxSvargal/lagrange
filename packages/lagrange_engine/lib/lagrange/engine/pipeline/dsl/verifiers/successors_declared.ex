defmodule Lagrange.Engine.Pipeline.Dsl.Verifiers.SuccessorsDeclared do
  @moduledoc "Every stage's `next` names a declared stage, or ends, parks or loops (`agents/FR-392`)."
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Engine.Pipeline.Dsl.StageEntity
  alias Lagrange.Engine.Pipeline.Dsl.Verifiers.Support
  alias Spark.Dsl.Verifier

  @impl Spark.Dsl.Verifier
  def verify(dsl), do: dsl |> errors(:compiled) |> Support.verdict()

  @doc "The errors in `dsl`; the mode does not matter, nothing here is resolved."
  @spec errors(map(), Support.mode()) :: [Spark.Error.DslError.t()]
  def errors(dsl, _mode) do
    stages = for %StageEntity{} = stage <- Verifier.get_entities(dsl, [:pipeline]), do: stage
    steps = MapSet.new(stages, &{&1.role, &1.pass})
    roles = MapSet.new(stages, & &1.role)

    for stage <- stages, message = refusal(stage.next, roles, steps), message != nil do
      Support.error(
        dsl,
        [:pipeline, :stage, stage.role],
        "stage #{Support.name({stage.role, stage.pass})}: #{message}"
      )
    end
  end

  defp refusal({:role, role}, roles, _steps) do
    if role in roles, do: nil, else: "next names #{inspect(role)}, which no stage declares"
  end

  defp refusal({:role, role, pass}, roles, steps) do
    cond do
      role not in roles -> "next names #{inspect(role)}, which no stage declares"
      {role, pass} in steps -> nil
      true -> "next names pass #{inspect(pass)} of #{inspect(role)}, which no stage declares"
    end
  end

  defp refusal(:complete, _roles, _steps), do: nil
  defp refusal(:done, _roles, _steps), do: nil
  defp refusal({:gate, kind}, _roles, _steps) when is_atom(kind), do: nil

  defp refusal({:loop_back, role, bound}, roles, _steps) when is_integer(bound) and bound > 0 do
    if role in roles,
      do: nil,
      else: "next loops back to #{inspect(role)}, which no stage declares"
  end

  defp refusal(other, _roles, _steps), do: "next #{inspect(other)} is not an edge"
end
