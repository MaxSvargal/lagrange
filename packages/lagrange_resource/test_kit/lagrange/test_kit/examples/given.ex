if Mix.env() == :test do
  defmodule Lagrange.Examples.Given do
    @moduledoc """
    Builds an example's state: a fresh tenant of the product module, the run
    scope for the example's actor kind, and each `given` record seeded in that tenant with
    its required `belongs_to` parents. A record is `{Resource, attrs}`, a
    named state of the resource (`:state`, `{Resource, :state}` or
    `{Resource, :state, attrs}`), its identity attributes unique to the
    example and its unset optional attributes nil (`verification/FR-007`,
    `verification/FR-012`).
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Info, Product}
    alias Lagrange.Resource.Verification

    @doc false
    @spec build(module(), atom() | map()) :: map()
    def build(companion, name) when is_atom(name),
      do: build(companion, Info.example(companion, name))

    def build(companion, example) do
      built = scoped(example, Info.product(companion))
      seed_given(Map.get(example.values, :given, []), built, default_resource(companion))
    end

    # A row's own `scope:` is the tags a test case would hold (`testing/FR-1269`).
    defp scoped(%{values: %{scope: tags}}, product) do
      %{tenant: tenant, actor: actor, scope: scope} =
        LagrangeTestKit.Scope.context(Map.new(tags), Product.impl(product))

      %{tenant: tenant, actor: actor, scope: scope}
    end

    defp scoped(example, product), do: base(example.actor, product)

    @doc "`built` with each `given` record seeded in its tenant, by name."
    @spec seed_given(keyword(), map(), module() | nil) :: map()
    def seed_given(given, built, default) do
      Enum.reduce(given, built, fn {name, entry}, built ->
        {resource, attributes} = record(entry, default)
        Map.put(built, name, seed(resource, reference(attributes, built), built.tenant))
      end)
    end

    @doc false
    @spec record(term(), module() | nil) :: {module(), map()}
    def record(state, default) when is_atom(state) and not is_nil(state),
      do: record({default, state}, default)

    def record({resource, state}, _default) when is_atom(state),
      do: {resource, Map.new(state!(resource, state))}

    def record({resource, state, attributes}, _default) when is_atom(state),
      do: {resource, resource |> state!(state) |> Map.new() |> Map.merge(Map.new(attributes))}

    def record({resource, attributes}, _default), do: {resource, Map.new(attributes)}

    @doc "The attributes of `resource`'s named state `name`; raises naming the states it has."
    @spec state!(module(), atom()) :: keyword()
    def state!(resource, name) do
      with true <- Verification.Info.verified?(resource),
           attributes when is_list(attributes) <- Verification.Info.state(resource, name) do
        attributes
      else
        _ ->
          known =
            if Verification.Info.verified?(resource),
              do: Verification.Info.states(resource),
              else: []

          raise ArgumentError,
                "#{inspect(resource)} declares no state #{inspect(name)}; its states are " <>
                  inspect(Enum.map(known, & &1.name))
      end
    end

    defp default_resource(companion) do
      case Info.subject(companion) do
        {module, _name} -> if Ash.Resource.Info.resource?(module), do: module
        _module -> nil
      end
    end

    @doc false
    @spec resolve(map(), [atom()], map()) :: map()
    def resolve(values, keys, built) do
      Enum.reduce(keys, values, fn key, values ->
        case Map.fetch(values, key) do
          {:ok, value} -> Map.put(values, key, reference(value, built))
          :error -> values
        end
      end)
    end

    defp reference({:given, name, field}, built) when is_map_key(built, name),
      do: built |> Map.fetch!(name) |> Map.fetch!(field)

    defp reference({:given, name, field, fun}, built) when is_map_key(built, name),
      do: fun.(reference({:given, name, field}, built))

    defp reference(value, built) when is_list(value), do: Enum.map(value, &reference(&1, built))

    defp reference(value, built) when is_map(value) and not is_struct(value),
      do: Map.new(value, fn {key, item} -> {reference(key, built), reference(item, built)} end)

    defp reference({key, item}, built), do: {key, reference(item, built)}
    defp reference(value, _built), do: value

    @doc """
    A fresh tenant of the product, and the actor of `kind` with the scope it
    runs in (`verification/FR-1233`).
    """
    @spec base(atom(), module() | nil) :: map()
    def base(kind, product \\ nil) do
      product = Product.impl(product)
      tenant = product.tenant([])
      {actor, scope} = actor(kind, tenant, product)
      %{tenant: tenant, scope: scope, actor: actor}
    end

    @doc """
    The actor of `kind` in `tenant` and its scope: `:member` is the product's
    member kind, `:anonymous` no actor, and `:other_tenant` the member of
    another fresh tenant.
    """
    @spec actor(atom(), term(), module() | nil) :: {term(), term()}
    def actor(kind, tenant, product \\ nil) do
      product = Product.impl(product)

      case kind do
        :other_tenant ->
          other = product.tenant([])
          {Product.actor!(product, :member, other), other}

        kind ->
          {Product.actor!(product, kind, tenant), tenant}
      end
      |> then(fn {actor, tenant} -> {actor, Product.scope(product, tenant, actor)} end)
    end

    @doc """
    Seeds `resource` with `attributes`, its tenant key and required parents
    filled, its identity attributes and each `:unique` value unique, and its
    other unset attributes at their default or nil.
    """
    @spec seed(module(), map(), struct()) :: struct()
    def seed(resource, attributes, tenant) do
      attributes =
        resource
        |> tenant_keys()
        |> Enum.reduce(attributes, &Map.put_new(&2, &1, tenant.id))
        |> parents(resource, tenant)
        |> defaults(resource)

      {resource, attributes}
      |> Ash.Generator.seed_generator()
      |> Ash.Generator.generate()
    end

    @doc false
    @spec references(module(), struct()) :: map()
    def references(resource, tenant) do
      resource
      |> tenant_keys()
      |> Map.new(&{&1, tenant.id})
      |> parents(resource, tenant)
    end

    defp defaults(attributes, resource) do
      identities =
        resource |> Ash.Resource.Info.identities() |> Enum.flat_map(& &1.keys) |> MapSet.new()

      resource
      |> Ash.Resource.Info.attributes()
      |> Enum.reject(&(&1.primary_key? or (&1.generated? and not &1.writable?)))
      |> Enum.reduce(attributes, fn attribute, attributes ->
        name = attribute.name

        case Map.fetch(attributes, name) do
          {:ok, :unique} -> Map.put(attributes, name, unique(name))
          {:ok, _value} -> attributes
          :error -> default(attributes, attribute, MapSet.member?(identities, name))
        end
      end)
    end

    defp default(attributes, %{name: name, type: type}, true)
         when type in [Ash.Type.String, Ash.Type.CiString],
         do: Map.put(attributes, name, unique(name))

    defp default(attributes, _attribute, true), do: attributes

    defp default(attributes, %{name: name, default: default}, false) when not is_nil(default),
      do: Map.put(attributes, name, value(default))

    defp default(attributes, %{name: name, allow_nil?: true}, false),
      do: Map.put(attributes, name, nil)

    defp default(attributes, _attribute, false), do: attributes

    defp value(fun) when is_function(fun, 0), do: fun.()
    defp value({module, fun, args}), do: apply(module, fun, args)
    defp value(value), do: value

    defp unique(name),
      do: "#{String.replace(to_string(name), "_", "-")}-#{System.unique_integer([:positive])}"

    @doc false
    @spec tenant_keys(module()) :: [atom()]
    def tenant_keys(resource) do
      content =
        with true <- Lagrange.Resource in Spark.extensions(resource),
             {:ok, key} <- Lagrange.Resource.Info.tenant_content_key(resource) do
          [key]
        else
          _ -> []
        end

      multitenancy = List.wrap(Ash.Resource.Info.multitenancy_attribute(resource))
      named = if Ash.Resource.Info.attribute(resource, :tenant_id), do: [:tenant_id], else: []

      Enum.uniq(content ++ multitenancy ++ named)
    end

    defp parents(attributes, resource, tenant) do
      resource
      |> Ash.Resource.Info.relationships()
      |> Enum.filter(&(&1.type == :belongs_to and not &1.allow_nil?))
      |> Enum.reduce(attributes, fn relationship, attributes ->
        case Map.pop(attributes, relationship.name) do
          {%{} = parent, attributes} ->
            Map.put(
              attributes,
              relationship.source_attribute,
              Map.fetch!(parent, relationship.destination_attribute)
            )

          {nil, attributes} ->
            Map.put_new_lazy(attributes, relationship.source_attribute, fn ->
              relationship.destination
              |> parent(tenant)
              |> Map.fetch!(relationship.destination_attribute)
            end)
        end
      end)
    end

    defp parent(resource, tenant) do
      case generator(resource) do
        {module, fun} ->
          {:ok, scope} = Lagrange.Scope.for_tenant(tenant)
          apply(module, fun, [[scope: scope]])

        nil ->
          seed(resource, %{}, tenant)
      end
    end

    defp generator(resource) do
      with [_root, context, name] <- Module.split(resource),
           generators when generators != nil <-
             Keyword.get(Lagrange.Examples.Fakes.options(), :generators),
           module = Module.concat([generators, context]),
           true <- Code.ensure_loaded?(module),
           fun = name |> Macro.underscore() |> String.to_atom(),
           true <- function_exported?(module, fun, 1) do
        {module, fun}
      else
        _ -> nil
      end
    end
  end
end
