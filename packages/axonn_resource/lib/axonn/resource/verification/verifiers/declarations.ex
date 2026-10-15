defmodule Axonn.Resource.Verification.Verifiers.Declarations do
  @moduledoc """
  Refuses a `verification` entry naming an action the resource lacks, an
  `ensures` that is not a `{Module, :fun}` reference, and an action carrying
  both `outcomes` and `untested` (`verification/FR-002`, `verification/FR-009`).
  """
  use Spark.Dsl.Verifier

  alias Axonn.Resource.Verification.{Ensures, Outcomes, Untested}
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl) do
    module = Verifier.get_persisted(dsl, :module)
    actions = dsl |> Ash.Resource.Info.actions() |> MapSet.new(& &1.name)
    entries = Verifier.get_entities(dsl, [:verification])

    errors =
      Enum.flat_map(entries, &unknown(&1, actions)) ++
        Enum.flat_map(entries, &reference/1) ++ both(entries)

    case errors do
      [] ->
        :ok

      [message | _] ->
        {:error, DslError.exception(module: module, path: [:verification], message: message)}
    end
  end

  defp unknown(%{action: action} = entry, actions) do
    if MapSet.member?(actions, action),
      do: [],
      else: ["#{kind(entry)} names #{inspect(action)}, which is not an action of this resource"]
  end

  defp reference(%Ensures{check: {module, fun}}) when is_atom(module) and is_atom(fun), do: []

  defp reference(%Ensures{action: action, check: check}),
    do: ["ensures #{inspect(action)} takes a {Module, :fun} reference, not #{inspect(check)}"]

  defp reference(_entry), do: []

  defp both(entries) do
    outcomes = for %Outcomes{action: action} <- entries, into: MapSet.new(), do: action

    for %Untested{action: action} <- entries, MapSet.member?(outcomes, action) do
      "#{inspect(action)} declares both outcomes and untested"
    end
  end

  defp kind(%Outcomes{}), do: "outcomes"
  defp kind(%Ensures{}), do: "ensures"
  defp kind(%Untested{}), do: "untested"
end
