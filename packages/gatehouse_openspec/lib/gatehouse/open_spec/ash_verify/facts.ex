defmodule Gatehouse.OpenSpec.AshVerify.Facts do
  @moduledoc """
  The structural facts of the Ash DSL a contract can speak about, as one
  flat map keyed by derived criterion id (`verification/FR-1078`), read by
  introspection of the product's domains. Ash is the product's dependency.
  """
  @moduledoc tier: :internal

  @compile {:no_warn_undefined, [Ash.Domain.Info, Ash.Resource.Info, Ash.Policy.Info]}

  @doc "Every fact of every resource of `domains`."
  @spec state([module()]) :: %{String.t() => map()}
  def state(domains) do
    for domain <- domains,
        resource <- Ash.Domain.Info.resources(domain),
        fact <- resource_facts(domain, resource),
        into: %{},
        do: fact
  end

  defp resource_facts(domain, resource) do
    r = "resource:" <> inspect(resource)
    actions = Ash.Resource.Info.actions(resource)

    attributes(r, resource) ++
      identities(r, resource) ++
      Enum.map(actions, &action(r, &1)) ++
      arguments(r, actions) ++
      [
        multitenancy(r, resource),
        {r <> "/policies", %{"count" => policy_count(domain, resource)}}
      ]
  end

  defp attributes(r, resource) do
    for attr <- Ash.Resource.Info.attributes(resource) do
      {"#{r}/attribute:#{attr.name}",
       %{
         "type" => inspect(attr.type),
         "allow_nil" => attr.allow_nil?,
         "public" => attr.public?,
         "default" => literal(attr.default),
         "constraints" => constraints(attr.constraints)
       }}
    end
  end

  defp identities(r, resource) do
    for identity <- Ash.Resource.Info.identities(resource),
        do: {"#{r}/identity:#{identity.name}", %{"keys" => name_set(identity.keys)}}
  end

  defp action(r, action) do
    {"#{r}/action:#{action.name}",
     %{
       "type" => to_string(action.type),
       "arguments" => action.arguments |> Enum.map(& &1.name) |> name_set(),
       "accept" => action |> Map.get(:accept) |> name_set()
     }}
  end

  defp arguments(r, actions) do
    for action <- actions, arg <- action.arguments do
      {"#{r}/action:#{action.name}/argument:#{arg.name}",
       %{"type" => inspect(arg.type), "allow_nil" => arg.allow_nil?}}
    end
  end

  defp multitenancy(r, resource) do
    {r <> "/multitenancy",
     %{
       "strategy" => inspect(Ash.Resource.Info.multitenancy_strategy(resource)),
       "attribute" => inspect(Ash.Resource.Info.multitenancy_attribute(resource))
     }}
  end

  defp policy_count(domain, resource) do
    if Code.ensure_loaded?(Ash.Policy.Info),
      do: length(Ash.Policy.Info.policies(domain, resource)),
      else: 0
  end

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

  defp constraints(constraints) when is_list(constraints),
    do: for({key, value} <- constraints, into: %{}, do: {to_string(key), literal(value)})

  defp constraints(_), do: %{}
end
