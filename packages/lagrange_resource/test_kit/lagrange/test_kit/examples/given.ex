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

    alias Lagrange.Examples.{Generator, Info, Product}
    alias Lagrange.Resource.Verification

    @place {__MODULE__, :seed_place}

    @doc false
    @spec build(module(), atom() | map()) :: map()
    def build(companion, name) when is_atom(name),
      do: build(companion, Info.example(companion, name))

    def build(companion, example) do
      product = Info.product(companion)
      built = scoped(example, product)
      seed_given(Map.get(example.values, :given, []), built, default_resource(companion), product)
    end

    # A row's own `scope:` is the tags a test case would hold (`testing/FR-1269`).
    defp scoped(%{values: %{scope: tags}}, product) do
      %{tenant: tenant, actor: actor, scope: scope} =
        LagrangeTestKit.Scope.context(Map.new(tags), Product.impl(product))

      %{tenant: tenant, actor: actor, scope: scope}
    end

    defp scoped(example, product), do: base(example.actor, product)

    @doc "`built` with each `given` record seeded in its tenant, by name."
    @spec seed_given(keyword(), map(), module() | nil, module() | nil) :: map()
    def seed_given(given, built, default, product \\ nil) do
      Enum.reduce(given, built, fn
        {name, {:version, of}}, built ->
          {row, version} = version!(Map.fetch!(built, of), built.tenant, product)
          built |> Map.put(of, row) |> Map.put(name, version)

        {name, entry}, built ->
          {resource, attributes} = record(entry, default)

          Map.put(
            built,
            name,
            seed(resource, reference(attributes, built), built.tenant, product)
          )
      end)
    end

    @doc "The `has_many` of `resource` that keeps its versions, by `version_source_id`, or nil."
    @spec versions(module()) :: Ash.Resource.Relationships.HasMany.t() | nil
    def versions(resource) do
      resource
      |> Ash.Resource.Info.relationships()
      |> Enum.find(&(&1.type == :has_many and &1.destination_attribute == :version_source_id))
    end

    # `verification/FR-9121`: the row updated once, as its member, through an update action that
    # takes a string, and a version that update wrote.
    defp version!(%resource{} = row, tenant, product) do
      relationship = versions(resource)
      {_actor, scope} = actor(:member, tenant, product)

      {action, attribute} =
        touch(resource) ||
          raise ArgumentError,
                "#{inspect(resource)} has no update action without required arguments that " <>
                  "accepts a string, so no version can be written for `version_id`"

      updated =
        row
        |> Ash.Changeset.for_update(
          action,
          %{attribute.name => unique(attribute.name, attribute)},
          scope: scope,
          authorize?: false
        )
        |> Ash.update!()

      case updated
           |> Ash.load!(relationship.name, scope: scope, authorize?: false)
           |> Map.fetch!(relationship.name) do
        [version | _] ->
          {updated, version}

        [] ->
          raise ArgumentError,
                "updating #{inspect(resource)} through #{inspect(action)} wrote no " <>
                  "#{inspect(relationship.destination)}"
      end
    end

    defp touch(resource) do
      resource
      |> Ash.Resource.Info.actions()
      |> Enum.filter(
        &(&1.type == :update and Enum.all?(&1.arguments, fn arg -> arg.allow_nil? end))
      )
      |> Enum.sort_by(&(not &1.primary?))
      |> Enum.find_value(fn action ->
        Enum.find_value(action.accept || [], fn name ->
          attribute = Ash.Resource.Info.attribute(resource, name)

          if attribute.type in [Ash.Type.String, Ash.Type.CiString] and
               not Keyword.has_key?(attribute.constraints || [], :match),
             do: {action.name, attribute}
        end)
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
    member kind, `:anonymous` no actor, and `:other_tenant` an actor of
    another fresh tenant of the kind its policies bind to a tenant
    (`verification/FR-9117`).
    """
    @spec actor(atom(), term(), module() | nil) :: {term(), term()}
    def actor(kind, tenant, product \\ nil) do
      product = Product.impl(product)

      case kind do
        :other_tenant ->
          other = product.tenant([])
          {other_actor(product, other), other}

        kind ->
          {Product.actor!(product, kind, tenant), tenant}
      end
      |> then(fn {actor, tenant} -> {actor, Product.scope(product, tenant, actor)} end)
    end

    # The bound kind is a kind of `actor_kinds/0`, built as itself: a kind the
    # product names `:member` is not its member kind.
    defp other_actor(product, other) do
      case Product.bound_kind(product) do
        nil -> Product.actor!(product, :member, other)
        kind -> Product.kind_actor!(product, kind, other)
      end
    end

    @doc """
    Seeds `resource` with `attributes`, its tenant key and required parents
    filled and each `:unique` value unique, through the first builder that
    applies (`verification/FR-9112`): the product's `seed/3` for a resource
    its `seeds/0` lists, else the configured generator of the resource, else
    `Ash.Generator`'s seed, with the identity attributes unique and the other
    unset attributes at their default or nil. Raises when the row does not
    hold an attribute it was given.
    """
    @spec seed(module(), map(), struct(), module() | nil) :: struct()
    def seed(resource, attributes, tenant, product \\ nil) do
      product = product || Product.configured()
      own = own(resource, attributes)

      filled =
        resource
        |> tenant_keys()
        |> Enum.reduce(attributes, &Map.put_new(&2, &1, tenant.id))
        |> parents(resource, tenant, product)

      {row, builder} =
        with false <- resource in Product.listed(product, :seeds),
             nil <- generated(resource, own, tenant) do
          row =
            {resource, filled |> defaults(resource) |> uniques() |> Generator.unset(resource)}
            |> Ash.Generator.seed_generator()
            |> StreamData.seeded(draw_seed(resource, attributes))
            |> Enum.at(0)
            |> Ash.Generator.generate()

          {row, "Ash.Generator"}
        else
          true -> {product.seed(resource, uniques(filled), tenant), "#{inspect(product)}.seed/3"}
          {row, builder} -> {row, builder}
        end

      held!(row, own, resource, builder)
    end

    @doc """
    Seeds a row `Generator.document/2` drew: the row, then each of its lines
    with the row's key, its tenant key and its required parents
    (`verification/FR-10454`).
    """
    @spec document(module(), map(), struct()) :: struct()
    def document(resource, drawn, tenant) do
      lines = Generator.lines(resource)
      {children, attributes} = Map.split(drawn, Enum.map(lines, & &1.name))
      row = seed(resource, Generator.unique(attributes, resource), tenant)

      for line <- lines, child <- Map.get(children, line.name, []) do
        key = Map.fetch!(row, line.source_attribute)
        child = Generator.unique(child, line.destination)
        seed(line.destination, Map.put(child, line.destination_attribute, key), tenant)
      end

      row
    end

    # One draw for a resource, the attributes a row names and the place of the row among the
    # process's seeds, on every run: a test is a process, so its rows come out the same each run
    # and two rows of one resource in it differ (an identity the row leaves unset stays free).
    defp draw_seed(resource, attributes) do
      place = Process.get(@place, 0)
      Process.put(@place, place + 1)
      :erlang.phash2({resource, attributes |> Map.keys() |> Enum.sort(), place})
    end

    # The attributes the example itself sets: what each builder must keep.
    defp own(resource, attributes) do
      for {name, value} <- attributes,
          value != :unique,
          attribute = Ash.Resource.Info.attribute(resource, name),
          into: %{},
          do: {attribute, value}
    end

    # A builder keeps a given value as the type stores it: cast, then constrained. A string's
    # default `trim?` stores "\b\n" as "\b", and that row holds what it was given.
    defp held!(row, own, resource, builder) do
      changed =
        for {attribute, value} <- own,
            {:ok, cast} <- [Ash.Type.cast_input(attribute.type, value, attribute.constraints)],
            {:ok, cast} <- [
              Ash.Type.apply_constraints(attribute.type, cast, attribute.constraints)
            ],
            not Ash.Type.equal?(attribute.type, cast, Map.get(row, attribute.name)),
            do:
              "#{inspect(attribute.name)} #{inspect(Map.get(row, attribute.name))}, given #{inspect(value)}"

      if changed == [],
        do: row,
        else:
          raise(
            ArgumentError,
            "#{builder} built #{inspect(resource)} with " <>
              Enum.join(changed, "; ") <> ": a builder keeps each attribute it is given"
          )
    end

    defp uniques(attributes) do
      Map.new(attributes, fn
        {name, :unique} -> {name, unique(name)}
        other -> other
      end)
    end

    # A row from the configured generator of `resource`, nil with none.
    defp generated(resource, own, tenant) do
      with {module, fun} <- generator(resource),
           {:ok, scope} <- Lagrange.Scope.for_tenant(tenant),
           opts =
             [scope: scope] ++ Enum.map(own, fn {attribute, value} -> {attribute.name, value} end),
           %{} = row <- row(apply(module, fun, [opts]), resource, own) do
        {row, "#{inspect(module)}.#{fun}/1"}
      else
        _ -> nil
      end
    end

    defp row(%{__struct__: resource} = row, resource, _own), do: row

    defp row(%StreamData{} = generator, resource, own) do
      generator
      |> StreamData.seeded(
        draw_seed(resource, Map.new(own, fn {attribute, _} -> {attribute.name, nil} end))
      )
      |> Enum.at(0)
      |> Ash.Generator.generate()
    end

    defp row(_other, _resource, _own), do: nil

    @doc """
    The names of `resource`'s database check constraints no builder answers:
    none when it has none, or when the product's `seeds/0` lists it or a
    configured generator builds it (`verification/FR-9112`).
    """
    @spec unbuilt_checks(module(), module() | nil) :: [String.t()]
    def unbuilt_checks(resource, product) do
      checks =
        if Ash.DataLayer.data_layer(resource) == AshPostgres.DataLayer,
          do: Enum.map(AshPostgres.DataLayer.Info.check_constraints(resource), & &1.name),
          else: []

      if checks == [] or resource in Product.listed(product, :seeds) or generator(resource),
        do: [],
        else: checks
    end

    @doc false
    @spec references(module(), struct()) :: map()
    def references(resource, tenant) do
      resource
      |> tenant_keys()
      |> Map.new(&{&1, tenant.id})
      |> parents(resource, tenant, Product.configured())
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
          {:ok, :unique} -> Map.put(attributes, name, unique(name, attribute))
          {:ok, _value} -> attributes
          :error -> default(attributes, attribute, MapSet.member?(identities, name))
        end
      end)
    end

    defp default(attributes, %{name: name, type: type} = attribute, true)
         when type in [Ash.Type.String, Ash.Type.CiString],
         do: Map.put(attributes, name, unique(name, attribute))

    # A boolean in an identity holds one value twice at most: a draw gives the same one to two
    # rows, so the row takes the attribute's default, else false.
    defp default(attributes, %{name: name, type: Ash.Type.Boolean, default: default}, true),
      do: Map.put(attributes, name, if(is_nil(default), do: false, else: value(default)))

    defp default(attributes, _attribute, true), do: attributes

    defp default(attributes, %{name: name, default: default}, false) when not is_nil(default),
      do: Map.put(attributes, name, value(default))

    defp default(attributes, %{name: name, allow_nil?: true}, false),
      do: Map.put(attributes, name, nil)

    defp default(attributes, _attribute, false), do: attributes

    defp value(fun) when is_function(fun, 0), do: fun.()
    defp value({module, fun, args}), do: apply(module, fun, args)
    defp value(value), do: value

    @doc false
    @spec unique(atom() | String.t(), map() | nil) :: String.t()
    def unique(name, attribute \\ nil)

    def unique(name, %{type: type, constraints: constraints})
        when type in [Ash.Type.String, Ash.Type.CiString] do
      constraints = constraints || []

      if Keyword.has_key?(constraints, :match),
        do: unique(name, nil),
        else: drawn(name, type, constraints)
    end

    def unique(name, _attribute),
      do: "#{String.replace(to_string(name), "_", "-")}-#{unique_suffix()}"

    # A string identity value of a seeded row: a body drawn from the process's seed, of a length
    # and alphabet that vary with it, then the unique suffix. A value the constraints refuse or
    # change takes the name's shape.
    @body_length 24

    defp drawn(name, type, constraints) do
      suffix = Integer.to_string(unique_suffix())

      room =
        min(@body_length, (constraints[:max_length] || @body_length) - String.length(suffix))

      body = if room > 0, do: body(room, constraints), else: ""
      value = body <> suffix

      case Ash.Type.apply_constraints(type, value, constraints) do
        {:ok, kept} -> if to_string(kept) == value, do: value, else: named(name, suffix)
        _refused -> named(name, suffix)
      end
    end

    defp body(room, constraints) do
      seed = :rand.uniform(4_294_967_295)
      size = :rand.uniform(room + 1) - 1

      body =
        [:printable, :alphanumeric, :ascii]
        |> Enum.map(&StreamData.string(&1, max_length: room))
        |> StreamData.one_of()
        |> StreamData.resize(size)
        |> StreamData.seeded(seed)
        |> Enum.at(0)

      if Keyword.get(constraints, :trim?, true), do: String.trim(body), else: body
    end

    defp named(name, suffix), do: "#{String.replace(to_string(name), "_", "-")}-#{suffix}"

    # A unique identity value comes from the process's seed: ExUnit seeds each test's `:rand` from
    # the run seed and the test's name, so one seed draws the same values on every run. The first
    # draw of a process picks a nine-digit base; later draws count up from it, so a process never
    # draws one value twice, and two tests collide only when their bases lie within their counts.
    @unique {__MODULE__, :unique}

    @doc false
    @spec unique_suffix() :: pos_integer()
    def unique_suffix do
      {base, count} = Process.get(@unique) || {100_000_000 + :rand.uniform(800_000_000), 0}
      Process.put(@unique, {base, count + 1})
      base + count
    end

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

    defp parents(attributes, resource, tenant, product) do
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
              |> seed(%{}, tenant, product)
              |> Map.fetch!(relationship.destination_attribute)
            end)
        end
      end)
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
