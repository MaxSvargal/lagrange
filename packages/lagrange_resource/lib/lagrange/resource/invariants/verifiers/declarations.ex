defmodule Lagrange.Resource.Invariants.Verifiers.Declarations do
  @moduledoc """
  Refuses an invariant whose `holds` reads a field `on` lacks, whose `after`
  names an action that writes no row of this resource, or whose `on` is
  another resource and names no `keys` (`platform/FR-127`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Ash.Resource.Info
  alias Spark.Dsl.Verifier
  alias Lagrange.Resource.Invariants.Invariant
  alias Spark.Error.DslError

  @impl true
  def verify(dsl) do
    module = Verifier.get_persisted(dsl, :module)

    dsl
    |> Verifier.get_entities([:invariants])
    |> Enum.filter(&match?(%Invariant{}, &1))
    |> Enum.find_value(:ok, fn invariant ->
      on = if invariant.on == module, do: dsl, else: invariant.on

      case problems(invariant, on, module, dsl) do
        [] ->
          nil

        [problem | _] ->
          {:error,
           DslError.exception(
             module: module,
             path: [:invariants, invariant.name],
             message: "invariant #{inspect(invariant.name)} #{problem}"
           )}
      end
    end)
  end

  defp problems(invariant, on, module, dsl),
    do: rows(invariant, on, module) ++ actions(invariant, dsl)

  defp rows(%{on: other, keys: nil}, _on, module) when other != module,
    do: ["is on #{inspect(other)} and names no `keys`, so it has no touched row"]

  defp rows(%{on: other} = invariant, on, _module) do
    cond do
      not (is_map(on) or Info.resource?(on)) ->
        ["is on #{inspect(other)}, which is not a resource"]

      Info.primary_action(on, :read) == nil ->
        ["is on #{inspect(other)}, which has no primary read"]

      true ->
        fields(invariant, on)
    end
  end

  defp fields(%{holds: holds, on: on_name}, on) do
    for %{attribute: field, relationship_path: path} <- Ash.Filter.list_refs(holds),
        name = name(field),
        missing = missing(on, path, name),
        missing != nil do
      "reads #{inspect(missing)}, which #{inspect(on_name)} does not have"
    end
  end

  defp missing(resource, [], name), do: if(Info.field(resource, name) == nil, do: name)

  defp missing(resource, [step | path], name) do
    case Info.relationship(resource, step) do
      nil -> step
      %{destination: destination} -> missing(destination, path, name)
    end
  end

  defp name(%{name: name}), do: name
  defp name(name), do: name

  defp actions(%{after: names}, dsl) do
    for name <- names, not writes?(Info.action(dsl, name)) do
      "names #{inspect(name)} in `after`, which is not a create, update or destroy of this resource"
    end
  end

  defp writes?(%{type: type}), do: type in [:create, :update, :destroy]
  defp writes?(nil), do: false
end
