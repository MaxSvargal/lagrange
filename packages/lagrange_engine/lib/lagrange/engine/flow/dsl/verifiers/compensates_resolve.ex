defmodule Lagrange.Engine.Flow.Dsl.Verifiers.CompensatesResolve do
  @moduledoc """
  A flow's `compensates` names a step of the flow that declares a
  compensation, and its `input:` a `{Module, :fun}` (`verification/FR-1244`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Engine.Flow.Info
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl) do
    dsl
    |> Info.compensates()
    |> Enum.find_value(:ok, fn law ->
      if message = problem(law, Info.step(dsl, law.step)) do
        {:error,
         DslError.exception(
           module: Verifier.get_persisted(dsl, :module),
           path: [:verification, :compensates, law.step],
           message: message
         )}
      end
    end)
  end

  defp problem(law, :error), do: "#{inspect(law.step)} is no step of this flow"

  defp problem(law, {:ok, %{compensate: nil}}),
    do: "step #{inspect(law.step)} declares no compensation"

  defp problem(%{input: nil}, _step), do: nil

  defp problem(%{input: {module, fun}}, _step) when is_atom(module) and is_atom(fun), do: nil

  defp problem(law, _step),
    do: "input: takes a {Module, :fun} answering a generator, not #{inspect(law.input)}"
end
