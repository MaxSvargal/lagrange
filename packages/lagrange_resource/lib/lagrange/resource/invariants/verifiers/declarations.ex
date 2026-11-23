defmodule Lagrange.Resource.Invariants.Verifiers.Declarations do
  @moduledoc """
  Refuses an `invariant` whose `holds` reads a field `on` lacks or whose
  `after` names an action this resource lacks (`platform/FR-127`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Resource.Invariants.Invariant
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl) do
    module = Verifier.get_persisted(dsl, :module)
    actions = dsl |> Ash.Resource.Info.actions() |> MapSet.new(& &1.name)

    errors =
      for %Invariant{} = invariant <- Verifier.get_entities(dsl, [:invariants]),
          message <- actions(invariant, actions) ++ fields(invariant, on(invariant, dsl, module)) do
        message
      end

    case errors do
      [] ->
        :ok

      [message | _] ->
        {:error, DslError.exception(module: module, path: [:invariants], message: message)}
    end
  end

  defp on(%Invariant{on: on}, dsl, module) when on in [nil, module], do: dsl
  defp on(%Invariant{on: on}, _dsl, _module), do: on

  defp actions(%Invariant{name: name, after: after_actions}, actions) do
    for action <- after_actions, not MapSet.member?(actions, action) do
      "invariant #{inspect(name)} names #{inspect(action)} in after, which is not an action of this resource"
    end
  end

  defp fields(%Invariant{name: name, holds: holds}, on) do
    holds
    |> Ash.Filter.list_refs()
    |> Enum.map(&field/1)
    |> Enum.uniq()
    |> Enum.filter(&is_nil(Ash.Resource.Info.field(on, &1)))
    |> Enum.map(
      &"invariant #{inspect(name)} reads #{inspect(&1)} in holds, which is not a field of #{label(on)}"
    )
  end

  defp field(%Ash.Query.Ref{relationship_path: [first | _]}), do: first
  defp field(%Ash.Query.Ref{attribute: attribute}) when is_atom(attribute), do: attribute
  defp field(%Ash.Query.Ref{attribute: %{name: name}}), do: name

  defp label(on) when is_atom(on), do: inspect(on)
  defp label(_dsl), do: "this resource"
end
