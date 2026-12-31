defmodule Gatehouse.OpenSpec.AshVerify.EscapeHatches do
  @moduledoc """
  The places where a resource leaves the declarative DSL
  (`verification/FR-1220`), read once for the grader and the sync.
  """
  @moduledoc tier: :internal

  @compile {:no_warn_undefined, [Ash.Resource.Info]}

  @doc """
  One `%{at: criterion_id, kind: kind}` per hatch of `resources`, sorted. A
  resource-level step is a hatch at each action it applies to.
  """
  @spec list([module()]) :: [%{at: String.t(), kind: String.t()}]
  def list(resources), do: resources |> Enum.flat_map(&hatches/1) |> Enum.sort()

  defp hatches(resource) do
    r = "resource:" <> inspect(resource)

    calculations =
      for calculation <- Ash.Resource.Info.calculations(resource),
          kind <- inline(calculation),
          do: %{at: "#{r}/calculation:#{calculation.name}", kind: kind}

    actions =
      for action <- Ash.Resource.Info.actions(resource),
          kind <- kinds(resource, action),
          do: %{at: "#{r}/action:#{action.name}", kind: kind}

    calculations ++ actions
  end

  defp kinds(resource, action) do
    own = for key <- ["manual", "modify_query"], set?(action, key), do: key
    own ++ inline(action) ++ Enum.flat_map(steps(resource, action), &inline/1)
  end

  defp set?(action, "manual"), do: Map.get(action, :manual) not in [nil, false]
  defp set?(action, "modify_query"), do: Map.get(action, :modify_query) != nil

  defp steps(resource, action) do
    validations =
      if Map.get(action, :skip_global_validations?),
        do: [],
        else: Ash.Resource.Info.validations(resource, action.type)

    Map.get(action, :changes, []) ++
      Map.get(action, :preparations, []) ++
      Ash.Resource.Info.changes(resource, action.type) ++
      Ash.Resource.Info.preparations(resource, action.type) ++ validations
  end

  defp inline(%{change: {Ash.Resource.Change.Function, _}}), do: ["change"]
  defp inline(%{validation: {Ash.Resource.Validation.Function, _}}), do: ["validation"]
  defp inline(%{preparation: {Ash.Resource.Preparation.Function, _}}), do: ["preparation"]
  defp inline(%{calculation: {Ash.Resource.Calculation.Function, _}}), do: ["calculation"]
  defp inline(%{run: {Ash.Resource.Action.ImplementationFunction, _}}), do: ["run"]
  defp inline(_declared), do: []
end
