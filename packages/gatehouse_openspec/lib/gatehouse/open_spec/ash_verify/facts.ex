defmodule Gatehouse.OpenSpec.AshVerify.Facts do
  @moduledoc """
  The structural facts of the Ash DSL a contract can speak about, as one
  flat map keyed by derived criterion id (`verification/FR-1078`,
  `verification/FR-1218`), read by introspection of the product's domains.
  Ash is the product's dependency.
  """
  @moduledoc tier: :internal

  @compile {:no_warn_undefined,
            [
              Ash.Domain.Info,
              Ash.Resource.Info,
              Ash.Policy.Info,
              AshStateMachine.Info,
              Decimal,
              Spark
            ]}

  @doc "Every fact of every resource of `domains`."
  @spec state([module()]) :: %{String.t() => map()}
  def state(domains) do
    for {domain, resource} <- resources(domains),
        fact <- resource_facts(domain, resource),
        into: %{},
        do: fact
  end

  @doc "`facts` split by the resource each is of, keyed by its `resource:<M>` id."
  @spec by_resource(%{String.t() => map()}) :: %{String.t() => %{String.t() => map()}}
  def by_resource(facts) do
    facts
    |> Enum.group_by(fn {id, _fact} -> id |> String.split("/") |> hd() end)
    |> Map.new(fn {resource, own} -> {resource, Map.new(own)} end)
  end

  @doc """
  Each resource of `domains` with its domain, then each embedded resource an
  attribute or argument type reaches, once, with the domain that reaches it.
  """
  @spec resources([module()]) :: [{module(), module()}]
  def resources(domains) do
    listed = for domain <- domains, r <- Ash.Domain.Info.resources(domain), do: {domain, r}
    with_embedded(listed, MapSet.new(listed, &elem(&1, 1)))
  end

  defp with_embedded([], _seen), do: []

  defp with_embedded([{domain, resource} = pair | rest], seen) do
    found = resource |> embedded_types() |> Enum.reject(&(&1 in seen))
    queue = rest ++ Enum.map(found, &{domain, &1})
    [pair | with_embedded(queue, MapSet.union(seen, MapSet.new(found)))]
  end

  defp embedded_types(resource) do
    arguments = resource |> Ash.Resource.Info.actions() |> Enum.flat_map(& &1.arguments)

    (Ash.Resource.Info.attributes(resource) ++ arguments)
    |> Enum.map(&item_type(&1.type))
    |> Enum.uniq()
    |> Enum.filter(&(Ash.Resource.Info.resource?(&1) and Ash.Resource.Info.embedded?(&1)))
  end

  defp item_type({:array, type}), do: item_type(type)
  defp item_type(type), do: type

  defp resource_facts(domain, resource) do
    r = "resource:" <> inspect(resource)
    actions = Ash.Resource.Info.actions(resource)

    [{r, %{"data_layer" => data_layer(resource)}}, multitenancy(r, resource)] ++
      attributes(r, resource) ++
      identities(r, resource) ++
      relationships(r, resource) ++
      Enum.map(actions, &action(r, &1)) ++
      arguments(r, actions) ++
      state_machine(r, resource) ++
      policies(r, domain, resource)
  end

  defp data_layer(resource) do
    if Ash.Resource.Info.embedded?(resource) do
      "embedded"
    else
      case Ash.Resource.Info.data_layer(resource) do
        Ash.DataLayer.Simple -> nil
        module -> inspect(module)
      end
    end
  end

  defp attributes(r, resource) do
    for attr <- Ash.Resource.Info.attributes(resource) do
      {"#{r}/attribute:#{attr.name}",
       attr
       |> typed()
       |> Map.merge(%{
         "public" => attr.public?,
         "default" => literal(attr.default),
         "primary_key" => attr.primary_key?
       })}
    end
  end

  defp typed(entry) do
    %{
      "type" => inspect(entry.type),
      "allow_nil" => entry.allow_nil?,
      "constraints" => constraints(entry.constraints),
      "min" => bound(entry.constraints, :min),
      "max" => bound(entry.constraints, :max)
    }
  end

  defp bound(constraints, key) when is_list(constraints) do
    with value when not is_nil(value) <- constraints[key], do: number(value)
  end

  defp bound(_constraints, _key), do: nil

  defp identities(r, resource) do
    for identity <- Ash.Resource.Info.identities(resource) do
      {"#{r}/identity:#{identity.name}",
       %{
         "keys" => name_set(identity.keys),
         "nils_distinct" => identity.nils_distinct?,
         "where" => with(where when not is_nil(where) <- identity.where, do: expression(where))
       }}
    end
  end

  defp relationships(r, resource) do
    for rel <- Ash.Resource.Info.relationships(resource) do
      {"#{r}/relationship:#{rel.name}",
       %{
         "type" => to_string(rel.type),
         "destination" => inspect(rel.destination),
         "source_attribute" => name(rel.source_attribute),
         "destination_attribute" => name(rel.destination_attribute)
       }}
    end
  end

  defp action(r, action) do
    {"#{r}/action:#{action.name}",
     %{
       "type" => to_string(action.type),
       "arguments" => action.arguments |> Enum.map(& &1.name) |> name_set(),
       "accept" => action |> Map.get(:accept) |> name_set(),
       "primary" => Map.get(action, :primary?) == true,
       "manual" => Map.get(action, :manual) not in [nil, false],
       "upsert" => Map.get(action, :upsert?) == true,
       "upsert_identity" => action |> Map.get(:upsert_identity) |> name()
     }}
  end

  defp arguments(r, actions) do
    for action <- actions,
        arg <- action.arguments,
        do: {"#{r}/action:#{action.name}/argument:#{arg.name}", typed(arg)}
  end

  defp multitenancy(r, resource) do
    {r <> "/multitenancy",
     %{
       "strategy" => inspect(Ash.Resource.Info.multitenancy_strategy(resource)),
       "attribute" => inspect(Ash.Resource.Info.multitenancy_attribute(resource))
     }}
  end

  defp state_machine(r, resource) do
    if AshStateMachine in Spark.extensions(resource),
      do: [states(r, resource) | transitions(r, resource)],
      else: []
  end

  defp states(r, resource) do
    {r <> "/state_machine",
     %{
       "attribute" => name(AshStateMachine.Info.state_machine_state_attribute!(resource)),
       "initial_states" => name_set(AshStateMachine.Info.state_machine_initial_states!(resource)),
       "states" => name_set(AshStateMachine.Info.state_machine_all_states(resource))
     }}
  end

  defp transitions(r, resource) do
    resource
    |> AshStateMachine.Info.state_machine_transitions()
    |> Enum.group_by(
      &"#{r}/transition:#{&1.action}:#{&1.from |> List.wrap() |> name_set() |> Enum.join("+")}",
      &List.wrap(&1.to)
    )
    |> Enum.map(fn {id, to} ->
      {id, %{"to" => to |> Enum.concat() |> Enum.uniq() |> name_set()}}
    end)
  end

  defp policies(r, domain, resource) do
    policies =
      if Code.ensure_loaded?(Ash.Policy.Info),
        do: Ash.Policy.Info.policies(domain, resource),
        else: []

    [
      {r <> "/policies", %{"count" => length(policies)}}
      | for(
          {policy, n} <- Enum.with_index(policies, 1),
          do: {"#{r}/policy:#{n}", %{"description" => policy.description}}
        )
    ]
  end

  @doc "A number as its normalized decimal text; anything else as `literal/1`."
  @spec number(term()) :: String.t()
  def number(value) when is_integer(value), do: Integer.to_string(value)
  def number(value) when is_float(value), do: value |> Decimal.from_float() |> number()

  def number(%{__struct__: Decimal} = value),
    do: value |> Decimal.normalize() |> Decimal.to_string(:normal)

  def number(value) when is_binary(value) do
    case Decimal.parse(value) do
      {number, ""} -> number(number)
      _ -> literal(value)
    end
  end

  def number(value), do: literal(value)

  @doc "An expression, or its text, as canonical quoted text; text that does not parse is kept."
  @spec expression(term()) :: String.t()
  def expression(text) when is_binary(text) do
    case Code.string_to_quoted(text) do
      {:ok, {:expr, _, [quoted]}} -> Macro.to_string(quoted)
      {:ok, quoted} -> Macro.to_string(quoted)
      {:error, _} -> text
    end
  end

  def expression(expression), do: expression |> inspect() |> expression()

  @doc """
  A default or constraint value in the string form a YAML scalar spells:
  `inspect/1`, a list as its sorted items, a regex as its source.
  """
  @spec literal(term()) :: String.t()
  def literal(value) when is_list(value),
    do: "[" <> (value |> Enum.map(&literal/1) |> Enum.sort() |> Enum.join(", ")) <> "]"

  def literal(%Regex{} = regex), do: Regex.source(regex)
  def literal(value), do: inspect(value)

  @doc "A list of names as sorted strings; anything else is `nil`."
  @spec name_set(term()) :: [String.t()] | nil
  def name_set(names) when is_list(names), do: names |> Enum.map(&to_string/1) |> Enum.sort()
  def name_set(_), do: nil

  defp name(nil), do: nil
  defp name(name), do: to_string(name)

  defp constraints(constraints) when is_list(constraints),
    do: for({key, value} <- constraints, into: %{}, do: {to_string(key), literal(value)})

  defp constraints(_), do: %{}
end
