defmodule Lagrange.Resource.Verification.Verifiers.Declarations do
  @moduledoc """
  Refuses a `verification` entry naming an action or attribute the resource
  lacks, an `ensures` or `requires` that is not a `{Module, :fun}` reference, and an action
  carrying both `outcomes` and `untested`, a `golden` form of a state the
  resource lacks, and a law of an action or field it lacks (`verification/FR-002`, `verification/FR-009`,
  `verification/FR-012`, `verification/FR-014`, `verification/FR-1244`,
  `verification/FR-1245`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Resource.Verification.{
    Commutes,
    Conserves,
    Ensures,
    Golden,
    Outcomes,
    Requires,
    State,
    Transition,
    Untested
  }

  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl) do
    module = Verifier.get_persisted(dsl, :module)
    actions = dsl |> Ash.Resource.Info.actions() |> MapSet.new(& &1.name)
    attributes = dsl |> Ash.Resource.Info.attributes() |> MapSet.new(& &1.name)
    entries = Verifier.get_entities(dsl, [:verification])

    errors =
      Enum.flat_map(entries, &unknown(&1, actions)) ++
        Enum.flat_map(entries, &attributes(&1, attributes)) ++
        Enum.flat_map(entries, &reference/1) ++
        both(entries) ++ stateless(entries) ++ measures(entries, dsl)

    case errors do
      [] ->
        :ok

      [message | _] ->
        {:error, DslError.exception(module: module, path: [:verification], message: message)}
    end
  end

  defp unknown(%State{}, _actions), do: []
  defp unknown(%Golden{}, _actions), do: []

  defp unknown(%Commutes{actions: names}, actions), do: absent("commutes", names, actions)
  defp unknown(%Conserves{over: names}, actions), do: absent("conserves", names, actions)

  defp unknown(%{action: action} = entry, actions) do
    if MapSet.member?(actions, action),
      do: [],
      else: ["#{kind(entry)} names #{inspect(action)}, which is not an action of this resource"]
  end

  defp absent(kind, names, actions) do
    for name <- names, not MapSet.member?(actions, name) do
      "#{kind} names #{inspect(name)}, which is not an action of this resource"
    end
  end

  defp attributes(%State{name: name, attributes: values}, attributes) do
    for {attribute, _value} <- values, not MapSet.member?(attributes, attribute) do
      "state #{inspect(name)} sets #{inspect(attribute)}, which is not an attribute of this resource"
    end
  end

  defp attributes(%Transition{action: action, attribute: attribute}, attributes) do
    if MapSet.member?(attributes, attribute),
      do: [],
      else: [
        "transition #{inspect(action)} names #{inspect(attribute)}, which is not an attribute"
      ]
  end

  defp attributes(_entry, _attributes), do: []

  defp reference(%kind{check: {module, fun}})
       when kind in [Ensures, Requires] and is_atom(module) and is_atom(fun), do: []

  defp reference(%kind{action: action, check: check} = entry) when kind in [Ensures, Requires],
    do: [
      "#{kind(entry)} #{inspect(action)} takes a {Module, :fun} reference, not #{inspect(check)}"
    ]

  defp reference(%Golden{render: {module, fun}}) when is_atom(module) and is_atom(fun), do: []

  defp reference(%Golden{name: name, render: render}),
    do: [
      "golden #{inspect(name)} takes render: a {Module, :fun} reference, not #{inspect(render)}"
    ]

  defp reference(_entry), do: []

  defp stateless(entries) do
    states = for %State{name: name} <- entries, into: MapSet.new(), do: name

    for %Golden{name: name, state: state} <- entries, not MapSet.member?(states, state) do
      "golden #{inspect(name)} names the state #{inspect(state)}, which the section does not declare"
    end
  end

  defp measures(entries, dsl) do
    for %Conserves{measure: measure} <- entries, is_nil(Ash.Resource.Info.field(dsl, measure)) do
      "conserves names #{inspect(measure)}, which is not a field of this resource"
    end
  end

  defp both(entries) do
    outcomes = for %Outcomes{action: action} <- entries, into: MapSet.new(), do: action

    for %Untested{action: action} <- entries, MapSet.member?(outcomes, action) do
      "#{inspect(action)} declares both outcomes and untested"
    end
  end

  defp kind(%Outcomes{}), do: "outcomes"
  defp kind(%Ensures{}), do: "ensures"
  defp kind(%Requires{}), do: "requires"
  defp kind(%Untested{}), do: "untested"
  defp kind(%Transition{}), do: "transition"
end
