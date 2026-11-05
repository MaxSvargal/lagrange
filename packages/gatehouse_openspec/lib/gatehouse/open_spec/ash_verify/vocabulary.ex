defmodule Gatehouse.OpenSpec.AshVerify.Vocabulary do
  @moduledoc """
  What makes a contract ungradeable rather than graded
  (`verification/FR-1078`): a key outside the graded vocabulary that
  carries content, a module the DSL does not hold and the contract does not
  mark `added` or `removed`, and a contract that states no claim and no
  scenario.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.AshVerify.Claims

  @graded %{
    "contract" => ~w(version status level requires resources scenarios),
    "resource" => ~w(module domain operation multitenancy attributes identities actions policies),
    "attribute" => ~w(name operation type allow_nil? public? default constraints),
    "identity" => ~w(name operation keys),
    "action" => ~w(name operation type arguments accept),
    "argument" => ~w(name type allow_nil?),
    "multitenancy" => ~w(strategy attribute reason),
    "policies" => ~w(minimum reason),
    "scenario" => ~w(id test app statement)
  }

  @doc "The graded keys at each level of a contract."
  @spec graded() :: %{String.t() => [String.t()]}
  def graded, do: @graded

  @doc "True when the contract makes no claim and declares no scenario."
  @spec states_nothing?(map()) :: boolean()
  def states_nothing?(contract),
    do: Claims.claims(contract) == [] and List.wrap(Map.get(contract, "scenarios", [])) == []

  @doc "Each module named and absent from `actual`, unless marked `added` or `removed`."
  @spec unknown_resources(map(), map()) :: [String.t()]
  def unknown_resources(contract, actual) do
    known = MapSet.new(Map.keys(actual), &(&1 |> String.split("/") |> hd()))

    for %{"module" => module} = resource <- Claims.resources(contract),
        is_binary(module),
        resource["operation"] not in ["added", "removed"],
        not MapSet.member?(known, "resource:" <> module),
        uniq: true,
        do: module
  end

  @doc "Each key outside the graded vocabulary that carries content, labelled with where it sits."
  @spec ungraded_keys(map()) :: [String.t()]
  def ungraded_keys(contract) do
    scenarios =
      contract
      |> Map.get("scenarios", [])
      |> List.wrap()
      |> Enum.flat_map(&outside(&1, "scenario", scenario_label(&1)))

    resources = contract |> Claims.resources() |> Enum.flat_map(&resource_outside/1)

    (outside(contract, "contract", "contract") ++ scenarios ++ resources)
    |> Enum.sort()
    |> Enum.uniq()
  end

  defp resource_outside(resource) when is_map(resource) do
    label = Map.get(resource, "module", "a resource naming no module")

    outside(resource, "resource", label) ++
      nested(resource, "attributes", "attribute", &"#{label}.#{&1}") ++
      nested(resource, "identities", "identity", &"#{label} identity #{&1}") ++
      Enum.flat_map(list(resource, "actions"), &action_outside(&1, label)) ++
      section(resource, "multitenancy", label) ++
      section(resource, "policies", label)
  end

  defp resource_outside(_), do: []

  defp action_outside(action, resource_label) when is_map(action) do
    label = "#{resource_label}.#{name_of(action)}"

    outside(action, "action", label) ++
      nested(action, "arguments", "argument", &"#{label}(#{&1})")
  end

  defp action_outside(_, _), do: []

  defp section(resource, key, label) do
    case Map.get(resource, key) do
      %{} = map -> outside(map, key, "#{label} #{key}")
      nil -> []
      _ when key == "policies" -> ["#{label}: policies"]
      _ -> []
    end
  end

  defp nested(map, key, level, label),
    do: Enum.flat_map(list(map, key), &outside(&1, level, label.(name_of(&1))))

  defp list(map, key), do: map |> Map.get(key, []) |> List.wrap()

  defp outside(map, level, label) when is_map(map) do
    graded = Map.fetch!(@graded, level)

    for {key, value} <- map,
        key not in graded,
        states_something?(value),
        do: "#{label}: #{key}#{did_you_mean(key, graded)}"
  end

  defp outside(_, _, _), do: []

  defp did_you_mean(key, graded) do
    case Enum.filter(graded, &near?(key, &1)) do
      [] -> ""
      near -> " (did you mean #{Enum.map_join(near, " or ", &"`#{&1}`")}?)"
    end
  end

  defp near?(key, key), do: false

  defp near?(key, graded),
    do:
      String.contains?(key, graded) or String.contains?(graded, key) or
        String.jaro_distance(key, graded) >= 0.9

  defp states_something?(value), do: value not in [nil, "", [], %{}]

  defp name_of(%{} = map), do: Map.get(map, "name", "?")
  defp name_of(_), do: "?"

  defp scenario_label(%{} = s), do: "scenario " <> to_string(Map.get(s, "id", "with no id"))
  defp scenario_label(_), do: "scenario"
end
