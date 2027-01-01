defmodule Gatehouse.OpenSpec.AshVerify.Claims do
  @moduledoc """
  The claims a contract's `resources:` make, each keyed by the criterion id
  its fact carries, and whether the DSL facts meet them
  (`verification/FR-1078`, `verification/FR-1217`). Only a field the contract states is compared:
  naming an attribute alone asserts that it exists.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.AshVerify.Facts

  @compile {:no_warn_undefined, [Ash.Type]}

  @doc "`{remaining_work, satisfied}`: the unmet claims described, the met ids sorted."
  @spec evaluate(map(), map()) :: {[map()], [String.t()]}
  def evaluate(contract, actual) do
    {unmet, met} =
      contract |> claims() |> Enum.split_with(fn {id, exp} -> not met?(id, exp, actual) end)

    {unmet |> Enum.map(&describe(&1, actual)) |> Enum.sort_by(& &1["criterion"]),
     met |> Enum.map(&elem(&1, 0)) |> Enum.sort()}
  end

  @doc "Every claim of the contract as `{criterion_id, expected}`."
  @spec claims(map()) :: [{String.t(), map()}]
  def claims(contract), do: contract |> resources() |> Enum.flat_map(&resource_claims/1)

  @doc "The criterion ids the contract claims."
  @spec keys(map()) :: MapSet.t(String.t())
  def keys(contract), do: contract |> claims() |> MapSet.new(&elem(&1, 0))

  @doc "The modules the contract names."
  @spec modules(map()) :: MapSet.t(String.t())
  def modules(contract),
    do: for(%{"module" => m} <- resources(contract), into: MapSet.new(), do: m)

  @doc "`{:module, name}` for each resource the contract declares `operation: added`."
  @spec added_modules(map()) :: [{:module, String.t()}]
  def added_modules(contract),
    do: for(%{"module" => m, "operation" => "added"} <- resources(contract), do: {:module, m})

  @doc false
  def resources(contract), do: contract |> Map.get("resources", []) |> List.wrap()

  @doc "The modules `contract` declares removed."
  @spec removed_modules(map()) :: [String.t()]
  def removed_modules(contract),
    do: for(%{"module" => module, "operation" => "removed"} <- resources(contract), do: module)

  defp resource_claims(%{"module" => module} = resource) do
    present = Map.get(resource, "operation") != "removed"

    data_layer_claims(module, resource, present) ++
      attribute_claims(module, resource, present) ++
      identity_claims(module, resource, present) ++
      relationship_claims(module, resource, present) ++
      state_machine_claims(module, resource, present) ++
      action_claims(module, resource, present) ++
      removed_claims(module, resource) ++
      multitenancy_claims(module, resource) ++
      policy_claims(module, resource)
  end

  defp resource_claims(_), do: []

  defp data_layer_claims(module, resource, present) do
    case resource["data_layer"] do
      nil -> []
      layer -> [{"resource:#{module}", %{present: present, data_layer: to_string(layer)}}]
    end
  end

  defp attribute_claims(module, resource, present) do
    for attr <- named(resource, "attributes") do
      {"resource:#{module}/attribute:#{attr["name"]}",
       %{
         present: present and kept?(attr),
         type: attr["type"],
         allow_nil: attr["allow_nil?"],
         public: attr["public?"],
         default: attr["default"],
         primary_key: attr["primary_key?"],
         constraints: attr["constraints"]
       }}
    end
  end

  defp identity_claims(module, resource, present) do
    for identity <- named(resource, "identities") do
      {"resource:#{module}/identity:#{identity["name"]}",
       %{
         present: present and kept?(identity),
         keys: Facts.name_set(identity["keys"]),
         nils_distinct: identity["nils_distinct?"],
         where: with(where when not is_nil(where) <- identity["where"], do: expression(where))
       }}
    end
  end

  defp expression(where) when is_binary(where), do: Facts.expression(where)
  defp expression(where), do: where

  defp relationship_claims(module, resource, present) do
    for relationship <- named(resource, "relationships") do
      {"resource:#{module}/relationship:#{relationship["name"]}",
       %{
         present: present and kept?(relationship),
         type: relationship["type"],
         destination: relationship["destination"],
         source_attribute: name(relationship["source_attribute"]),
         destination_attribute: name(relationship["destination_attribute"])
       }}
    end
  end

  defp state_machine_claims(module, resource, present) do
    case resource["state_machine"] do
      %{} = machine ->
        [
          {"resource:#{module}/state_machine",
           %{
             present: present,
             attribute: name(machine["attribute"]),
             initial_states: names(machine["initial_states"]),
             states: names(machine["states"])
           }}
          | transition_claims(module, machine, present)
        ]

      _ ->
        []
    end
  end

  defp transition_claims(module, machine, present) do
    machine
    |> Map.get("transitions")
    |> List.wrap()
    |> Enum.filter(&transition?/1)
    |> Enum.group_by(
      &"resource:#{module}/transition:#{name(&1["action"])}:#{Enum.join(names(&1["from"]), "+")}",
      &List.wrap(&1["to"])
    )
    |> Enum.map(fn {id, to} ->
      {id, %{present: present, to: if([] not in to, do: to |> Enum.concat() |> names())}}
    end)
  end

  @doc "True when `entry` names the action and the states a transition's id is made of."
  @spec transition?(term()) :: boolean()
  def transition?(%{"action" => action, "from" => from}),
    do: action != nil and from not in [nil, []]

  def transition?(_entry), do: false

  defp removed_claims(module, resource) do
    for id <- List.wrap(resource["removed"]),
        relative = fact_id(id),
        do: {"resource:#{module}/#{relative}", %{present: false}}
  end

  @doc """
  `id` as a resource's own fact spells it, the states of a transition sorted;
  `nil` for an id no fact carries.
  """
  @spec fact_id(term()) :: String.t() | nil
  def fact_id("transition:" <> rest) do
    with [action, from] when action != "" and from != "" <- String.split(rest, ":"),
         do: "transition:#{action}:#{from |> String.split("+") |> names() |> Enum.join("+")}",
         else: (_ -> nil)
  end

  def fact_id(id) when is_binary(id) do
    if id =~
         ~r"\A(state_machine|(attribute|identity|relationship|action|policy):[^/:]+|action:[^/:]+/argument:[^/:]+)\z",
       do: id
  end

  def fact_id(_id), do: nil

  defp name(nil), do: nil
  defp name(name), do: name |> to_string() |> String.trim_leading(":")

  defp names(nil), do: nil
  defp names(names), do: names |> List.wrap() |> Enum.map(&name/1) |> Enum.uniq() |> Enum.sort()

  defp action_claims(module, resource, present) do
    Enum.flat_map(named(resource, "actions"), fn action ->
      id = "resource:#{module}/action:#{action["name"]}"
      present = present and kept?(action)

      arguments =
        for arg <- named(action, "arguments"),
            do:
              {"#{id}/argument:#{arg["name"]}",
               %{
                 present: present,
                 type: arg["type"],
                 allow_nil: arg["allow_nil?"],
                 constraints: arg["constraints"]
               }}

      [
        {id,
         %{
           present: present,
           type: action["type"],
           accept: Facts.name_set(action["accept"]),
           primary: action["primary?"],
           manual: action["manual?"],
           upsert: action["upsert?"],
           upsert_identity: name(action["upsert_identity"])
         }}
        | arguments
      ]
    end)
  end

  defp multitenancy_claims(module, resource) do
    case Map.get(resource, "multitenancy") do
      %{"strategy" => strategy} = m ->
        [
          {"resource:#{module}/multitenancy",
           %{
             present: true,
             strategy: strategy(strategy),
             tenant_attribute: if(m["attribute"], do: ":#{m["attribute"]}")
           }}
        ]

      _ ->
        []
    end
  end

  defp policy_claims(module, resource) do
    case Map.get(resource, "policies") do
      %{"minimum" => minimum} when is_integer(minimum) ->
        [{"resource:#{module}/policies", %{present: true, min_policies: minimum}}]

      _ ->
        []
    end
  end

  defp named(map, key) do
    for entry <- map |> Map.get(key, []) |> List.wrap(),
        is_map(entry),
        not is_nil(entry["name"]),
        do: entry
  end

  defp kept?(entry), do: Map.get(entry, "operation", "added") != "removed"

  defp strategy("none"), do: "nil"
  defp strategy(other), do: ":" <> to_string(other)

  defp met?(id, expected, actual) do
    case {Map.fetch(actual, id), expected} do
      {:error, %{present: present}} -> not present
      {{:ok, _}, %{present: false}} -> false
      {{:ok, found}, expected} -> Enum.all?(expected, &field_matches?(&1, found))
    end
  end

  defp field_matches?({:present, _}, _found), do: true
  defp field_matches?({_field, nil}, _found), do: true
  defp field_matches?({:type, t}, found), do: type_matches?(found["type"], t)
  defp field_matches?({:tenant_attribute, a}, found), do: found["attribute"] == a
  defp field_matches?({:default, d}, found), do: literal_matches?(found["default"], d)
  defp field_matches?({:constraints, c}, found), do: constraints_match?(found, c)
  defp field_matches?({:data_layer, d}, found), do: data_layer_matches?(found["data_layer"], d)

  defp field_matches?({:min_policies, minimum}, found),
    do: is_integer(found["count"]) and found["count"] >= minimum

  defp field_matches?({field, value}, found), do: found[to_string(field)] == value

  defp data_layer_matches?(nil, expected), do: expected in ["simple", "Ash.DataLayer.Simple"]

  defp data_layer_matches?(found, expected) do
    short = Macro.camelize(expected)
    found in [expected, "Ash#{short}.DataLayer", "Ash.DataLayer.#{short}"]
  end

  defp literal_matches?(found, expected) when is_binary(expected),
    do: found == expected or found == inspect(expected)

  defp literal_matches?(found, expected) when is_list(expected),
    do: found == expected_literal(expected)

  defp literal_matches?(found, expected), do: found == Facts.literal(expected)

  defp constraints_match?(%{"constraints" => %{} = constraints} = found, %{} = expected) do
    Enum.all?(expected, fn
      {"one_of", values} when is_list(values) ->
        accepted = list_items(constraints["one_of"])
        Enum.all?(values, &(expected_literal(&1) in accepted))

      {bound, value} when bound in ["min", "max"] and not is_nil(value) ->
        found[bound] == Facts.number(value) or literal_matches?(constraints[bound], value)

      {key, value} ->
        literal_matches?(Map.get(constraints, to_string(key)), value)
    end)
  end

  defp constraints_match?(_found, _expected), do: false

  defp list_items("[" <> rest),
    do: rest |> String.trim_trailing("]") |> String.split(", ", trim: true)

  defp list_items(_found), do: []

  defp expected_literal(value) when is_list(value),
    do: "[" <> (value |> Enum.map(&expected_literal/1) |> Enum.sort() |> Enum.join(", ")) <> "]"

  defp expected_literal(":" <> _ = atom_literal), do: atom_literal
  defp expected_literal(value), do: inspect(value)

  defp type_matches?(nil, _expected), do: false

  defp type_matches?(found, expected) do
    case {array_of(found), array_of(expected)} do
      {{:array, found}, {:array, expected}} -> type_matches?(found, expected)
      {{:array, _}, _} -> false
      {_, {:array, _}} -> false
      _ -> last_segment(found) == type_name(expected)
    end
  end

  defp array_of("{:array, " <> item), do: {:array, String.trim_trailing(item, "}")}

  defp array_of(%{} = expected) do
    case Enum.split_with(Map.keys(expected), &(&1 == ":array")) do
      {[":array"], [item]} -> {:array, item}
      _ -> :scalar
    end
  end

  defp array_of(_other), do: :scalar

  defp last_segment(name), do: name |> to_string() |> String.split(".") |> List.last()

  defp type_name(":" <> short), do: ash_type_name(short)
  defp type_name(other), do: last_segment(other)

  defp ash_type_name(short) do
    with true <- Code.ensure_loaded?(Ash.Type),
         module when is_atom(module) <- Ash.Type.get_type(String.to_existing_atom(short)),
         "Elixir." <> name <- Atom.to_string(module) do
      last_segment(name)
    else
      _ -> Macro.camelize(short)
    end
  rescue
    ArgumentError -> Macro.camelize(short)
  end

  defp describe({id, expected}, actual) do
    reason =
      cond do
        expected[:present] == false -> "should be absent, but is still declared"
        not Map.has_key?(actual, id) -> "not declared in the DSL"
        true -> "declared, but does not match the contract: #{inspect(Map.get(actual, id))}"
      end

    %{"criterion" => id, "reason" => reason}
  end
end
