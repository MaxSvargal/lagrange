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

  @prose ~w(reason why what note)

  @graded Map.new(
            %{
              "contract" =>
                ~w(version status level requires resources scenarios non_goals escape_hatches),
              "resource" =>
                ~w(module domain operation data_layer multitenancy attributes identities
                   relationships state_machine actions policies removed),
              "attribute" =>
                ~w(name operation type allow_nil? public? primary_key? default constraints),
              "identity" => ~w(name operation keys nils_distinct? where),
              "relationship" =>
                ~w(name operation type destination source_attribute destination_attribute),
              "state_machine" => ~w(attribute initial_states states transitions),
              "transition" => ~w(action from to),
              "action" =>
                ~w(name operation type arguments accept primary? manual? upsert? upsert_identity),
              "argument" => ~w(name type allow_nil? constraints),
              "multitenancy" => ~w(strategy attribute),
              "policies" => ~w(minimum),
              "scenario" => ~w(id test app statement),
              "non_goal" => ~w(paths),
              "escape_hatch" => ~w(at)
            },
            fn {level, keys} -> {level, keys ++ @prose} end
          )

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

    (outside(contract, "contract", "contract") ++
       entries(contract, "non_goals", "non_goal", "contract", &non_goal?/1) ++
       entries(contract, "escape_hatches", "escape_hatch", "contract", &escape_hatch?/1) ++
       scenarios ++ resources)
    |> Enum.sort()
    |> Enum.uniq()
  end

  # The entries of a list whose shape gives no claim, then the ungraded keys of the rest.
  defp entries(map, key, level, label, graded?) do
    Enum.flat_map(list(map, key), fn entry ->
      if graded?.(entry),
        do: outside(entry, level, "#{label} #{key}"),
        else: ["#{label}: #{key} #{inspect(entry)}"]
    end)
  end

  defp non_goal?(entry), do: is_binary(entry) or (is_map(entry) and strings?(entry["paths"]))
  defp escape_hatch?(entry), do: is_map(entry) and strings?(entry["at"])
  defp relationship?(entry), do: is_map(entry) and entry["name"] != nil

  defp strings?(value), do: value |> List.wrap() |> Enum.all?(&is_binary/1)

  defp resource_outside(resource) when is_map(resource) do
    label = Map.get(resource, "module", "a resource naming no module")

    outside(resource, "resource", label) ++
      nested(resource, "attributes", "attribute", &"#{label}.#{&1}") ++
      nested(resource, "identities", "identity", &"#{label} identity #{&1}") ++
      entries(resource, "relationships", "relationship", label, &relationship?/1) ++
      entries(resource, "removed", nil, label, &(Claims.fact_id(&1) != nil)) ++
      Enum.flat_map(list(resource, "actions"), &action_outside(&1, label)) ++
      section(resource, "state_machine", label) ++
      transitions_outside(resource["state_machine"], label) ++
      section(resource, "multitenancy", label) ++
      section(resource, "policies", label)
  end

  defp resource_outside(_), do: []

  defp transitions_outside(%{} = machine, label),
    do: entries(machine, "transitions", "transition", label, &Claims.transition?/1)

  defp transitions_outside(_machine, _label), do: []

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
      _ when key in ["policies", "state_machine"] -> ["#{label}: #{key}"]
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
