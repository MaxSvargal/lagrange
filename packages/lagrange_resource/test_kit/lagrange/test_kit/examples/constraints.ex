if Mix.env() == :test do
  defmodule Lagrange.Examples.Constraints do
    @moduledoc """
    Examples derived from what a create or update action accepts
    (`verification/FR-1235`): one refusal per declared constraint of each
    accepted attribute and argument (required, `max_length`, `min_length`,
    `match`, `one_of`, `min`, `max`), one duplicate per identity of a create,
    and one read-back per create and update. A refusal expects the action's
    invalid error on the field, its message in each locale the product
    ships, and no row written. A constraint the kit cannot break, and an
    attribute the action sets after input, is named in the suite's summary.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Given, Info, Product, Runner}

    @kinds [:constraint, :duplicate, :read_back]
    @breakable [:max_length, :min_length, :match, :one_of, :min, :max]
    @harmless [
      :trim?,
      :allow_empty?,
      :unsafe_to_atom?,
      :precision,
      :scale,
      :round?,
      :nil_items?,
      :remove_nil_items?,
      :empty_values,
      :storage_type,
      :instance_of,
      :items,
      :fields,
      :embed_nil_values?,
      :cast_dates_as,
      :timezone,
      :include_nil?
    ]
    @candidates ["!", "~ ~", "0", "a", "A", "-", "!!!!!!!!"]

    @doc "Whether `example` is one this module derives and runs."
    @spec derived?(map()) :: boolean()
    def derived?(%{derived: {_base, change}}) when is_tuple(change),
      do: elem(change, 0) in @kinds

    def derived?(_example), do: false

    @doc "The examples derived from `action`'s accepted fields and identities, from `base`."
    @spec derive(module(), struct(), map()) :: [map()]
    def derive(resource, %{type: type} = action, base) when type in [:create, :update] do
      refusals(resource, action, base) ++
        duplicates(resource, action, base) ++ read_back(resource, action, base)
    end

    def derive(_resource, _action, _base), do: []

    @doc """
    The summary entries of `{resource, action}`: each constraint the kit
    cannot break, and the attributes the action sets after input, which its
    read-back does not compare.
    """
    @spec skipped({module(), atom()}) :: [{String.t(), String.t()}]
    def skipped({resource, name} = subject) do
      case Ash.Resource.Info.action(resource, name) do
        %{type: type} = action when type in [:create, :update] ->
          unbreakable =
            for field <- fields(resource, action),
                {constraint, :skip} <- breakers(field, action, resource),
                do:
                  {Info.key(subject, :"#{field.name}/#{constraint}"),
                   "the kit cannot break constraint #{inspect(constraint)} of #{inspect(field.name)}"}

          set = set_after_input(action)

          unbreakable ++
            if set == [],
              do: [],
              else: [
                {Info.key(subject, :read_back),
                 "set by the action after input, not compared: " <>
                   Enum.map_join(set, ", ", &inspect/1)}
              ]

        _action ->
          []
      end
    end

    @doc "The values of a derived example: the base input with its one change."
    @spec values(map(), tuple()) :: map()
    def values(values, {:constraint, field, _constraint, value}) do
      Map.update(values, :input, %{field => value}, &Map.put(Map.new(&1), field, value))
    end

    def values(values, _change), do: values

    @doc "Runs a derived refusal, duplicate or read-back of `subject` on `built`."
    @spec run(module(), {module(), atom()}, map(), map()) :: :ok
    def run(companion, {resource, name}, %{derived: {_base, change}} = example, built) do
      action = Ash.Resource.Info.action(resource, name)
      product = Product.impl(companion)

      case change do
        {:constraint, field, constraint, _value} ->
          refusal(resource, action, example, built, product, {field, constraint})

        {:duplicate, identity, keys} ->
          duplicate(resource, action, example, built, product, {identity, keys})

        {:read_back, set} ->
          read_back!(resource, action, example, built, product, set)
      end
    end

    defp refusal(resource, action, example, built, product, {field, constraint}) do
      before = rows(resource, built, product)
      result = Runner.call(resource, action, example, built)
      written = length(rows(resource, built, product)) - length(before)
      changed? = rows(resource, built, product) != before

      case on_field(result, [field]) do
        {:ok, error} when not changed? ->
          locales!(example, product, error)

        {:ok, _error} ->
          fail!(example, "#{field} #{constraint} was refused, but a row was written or changed")

        {:none, other} ->
          fail!(
            example,
            "#{field} #{constraint}: expected the invalid error on #{inspect(field)}, got " <>
              "#{describe(other)}; #{written} row written" <>
              if(changed? and written == 0, do: ", a row changed", else: "")
          )
      end
    end

    defp duplicate(resource, action, example, built, product, {identity, keys}) do
      before = length(rows(resource, built, product))
      example = %{example | values: fresh(example.values, resource, action, [])}

      case Runner.call(resource, action, example, built) do
        {:ok, _first} ->
          :ok

        other ->
          fail!(example, "the first row of #{identity} was not written: #{describe(other)}")
      end

      second = %{example | values: fresh(example.values, resource, action, keys)}
      result = Runner.call(resource, action, second, built)
      written = length(rows(resource, built, product)) - before

      case on_field(result, keys) do
        {:ok, _error} when written == 1 ->
          :ok

        _other ->
          fail!(
            example,
            "identity #{inspect(identity)} on #{inspect(keys)}: the second row got " <>
              "#{describe(result)}; #{written} rows written"
          )
      end
    end

    defp read_back!(resource, action, example, built, product, set) do
      values = fresh(example.values, resource, action, [])
      input = filled(values[:input] || %{}, resource, action)
      example = put_in(example.values[:input], input)

      record =
        case Runner.call(resource, action, example, built) do
          {:ok, record} -> record
          other -> fail!(example, "the action did not write: #{describe(other)}")
        end

      read = Ash.Resource.Info.primary_action!(resource, :read)
      keys = Ash.Resource.Info.primary_key(resource)

      stored =
        case Ash.get(resource, Map.take(record, keys),
               action: read.name,
               authorize?: false,
               scope: Product.scope(product, built.tenant, nil)
             ) do
          {:ok, stored} -> stored
          _not_found -> nil
        end

      lost =
        for name <- action.accept,
            name not in set,
            Map.has_key?(input, name),
            attribute = Ash.Resource.Info.attribute(resource, name),
            {:ok, want} <- [cast(attribute, Map.fetch!(input, name))],
            got <- [stored && Map.get(stored, name)],
            not Ash.Type.equal?(attribute.type, want, got, attribute.constraints),
            do: "#{name}: given #{inspect(Map.fetch!(input, name))}, read #{inspect(got)}"

      if lost != [], do: fail!(example, "read back differs: " <> Enum.join(lost, "; "))
      :ok
    end

    defp cast(attribute, value) do
      with {:ok, value} <- Ash.Type.cast_input(attribute.type, value, attribute.constraints) do
        Ash.Type.apply_constraints(attribute.type, value, attribute.constraints)
      end
    end

    defp refusals(resource, action, base) do
      for field <- fields(resource, action),
          {constraint, value} <- breakers(field, action, resource),
          value != :skip do
        derived(
          base,
          :"#{field.name}/#{constraint}",
          {:invalid, field.name},
          {:constraint, field.name, constraint, value}
        )
      end
    end

    defp duplicates(resource, %{type: :create} = action, base) do
      settable = MapSet.new(action.accept ++ Given.tenant_keys(resource))

      for identity <- Ash.Resource.Info.identities(resource),
          Enum.all?(identity.keys, &MapSet.member?(settable, &1)) do
        derived(
          base,
          :"#{identity.name}/duplicate",
          {:invalid, hd(identity.keys)},
          {:duplicate, identity.name, identity.keys}
        )
      end
    end

    defp duplicates(_resource, _action, _base), do: []

    defp read_back(_resource, %{accept: []}, _base), do: []

    defp read_back(_resource, action, base),
      do: [derived(base, :read_back, :ok, {:read_back, set_after_input(action)})]

    defp derived(base, name, outcome, change) do
      base
      |> Map.merge(%{name: name, outcome: outcome, setup?: false, derived: {base.name, change}})
      |> Map.delete(:key)
    end

    @doc false
    @spec fields(module(), struct()) :: [map()]
    def fields(resource, action) do
      attributes =
        for name <- action.accept,
            attribute = Ash.Resource.Info.attribute(resource, name),
            do: Map.take(attribute, [:name, :type, :constraints, :allow_nil?, :default])

      arguments =
        for argument <- action.arguments,
            argument.public?,
            do: Map.take(argument, [:name, :type, :constraints, :allow_nil?, :default])

      attributes ++ arguments
    end

    @doc false
    @spec breakers(map(), struct(), module()) :: [{atom(), term()}]
    def breakers(field, action, resource) do
      required(field, action) ++ typed(field, resource)
    end

    defp required(%{allow_nil?: false, name: name}, action) do
      if name in List.wrap(Map.get(action, :allow_nil_input)) or name in set_after_input(action),
        do: [],
        else: [{:required, nil}]
    end

    defp required(_field, _action), do: []

    defp typed(%{type: type, constraints: constraints}, _resource) do
      type = Ash.Type.get_type(type)
      builtin? = builtin?(type)

      for {constraint, value} <- constraints || [],
          constraint not in @harmless,
          not is_nil(value),
          breaker = break(builtin?, type, constraint, value, constraints),
          breaker != nil,
          do: breaker
    end

    defp builtin?(type), do: match?(["Ash", "Type" | _], Module.split(type))

    defp break(false, _type, constraint, _value, _constraints), do: {constraint, :skip}

    defp break(true, _type, :max_length, max, _constraints) when is_integer(max),
      do: {:max_length, String.duplicate("a", max + 1)}

    defp break(true, _type, :min_length, min, _constraints) when is_integer(min) and min > 1,
      do: {:min_length, String.duplicate("a", min - 1)}

    defp break(true, _type, :min_length, _min, _constraints), do: nil

    defp break(true, _type, :one_of, values, _constraints) when is_list(values),
      do: {:one_of, :lagrange_outside_one_of}

    defp break(true, _type, :match, regex, constraints) do
      regex = if is_binary(regex), do: Regex.compile!(regex), else: regex
      min = constraints[:min_length] || 1
      max = constraints[:max_length]

      case Enum.find(@candidates, fn candidate ->
             length = String.length(candidate)

             length >= min and (is_nil(max) or length <= max) and
               not Regex.match?(regex, candidate)
           end) do
        nil -> {:match, :skip}
        value -> {:match, value}
      end
    end

    defp break(true, _type, :min, min, _constraints), do: {:min, step(min, -1)}
    defp break(true, _type, :max, max, _constraints), do: {:max, step(max, 1)}

    defp break(true, _type, constraint, value, _constraints)
         when constraint in @breakable or value == false,
         do: nil

    defp break(true, _type, constraint, _value, _constraints), do: {constraint, :skip}

    defp step(value, by) when is_integer(value), do: value + by
    defp step(value, by) when is_float(value), do: value + by * 1.0
    defp step(%Decimal{} = value, by), do: Decimal.add(value, by)

    defp set_after_input(action) do
      action.changes
      |> Enum.flat_map(fn
        %Ash.Resource.Change{change: {Ash.Resource.Change.SetAttribute, opts}} ->
          [opts[:attribute]]

        _change ->
          []
      end)
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()
    end

    defp on_field({:error, error}, fields) do
      error = Ash.Error.to_error_class(error)

      found =
        with %Ash.Error.Invalid{errors: errors} <- error do
          Enum.find(errors, fn inner ->
            Map.get(inner, :field) in fields or
              Enum.any?(List.wrap(Map.get(inner, :fields)), &(&1 in fields))
          end)
        end

      if is_struct(found) and not is_struct(found, Ash.Error.Invalid),
        do: {:ok, found},
        else: {:none, {:error, error}}
    end

    defp on_field(other, _fields), do: {:none, other}

    defp locales!(example, product, error) do
      case Product.locales(product) do
        [] ->
          :ok

        [_source | others] ->
          {msgid, bindings} = msgid(error)

          for locale <- others do
            case product.translate(locale, msgid, bindings) do
              {:ok, _text} ->
                :ok

              {:default, _text} ->
                fail!(example, "no #{locale} message for msgid #{inspect(msgid)}")
            end
          end

          :ok
      end
    end

    defp msgid(%Ash.Error.Changes.Required{}), do: {"is required", %{}}

    defp msgid(%{message: message} = error) when is_binary(message),
      do: {message, Map.new(Map.get(error, :vars) || [])}

    defp msgid(error), do: {Exception.message(error), %{}}

    defp fresh(values, resource, action, keys) do
      other =
        resource
        |> Ash.Resource.Info.identities()
        |> Enum.flat_map(& &1.keys)
        |> Enum.uniq()
        |> Enum.filter(&(&1 in action.accept and &1 not in keys and string?(resource, &1)))

      Map.update(values, :input, %{}, fn input ->
        Enum.reduce(other, Map.new(input), fn key, input ->
          Map.put(input, key, "#{key}-#{System.unique_integer([:positive])}")
        end)
      end)
    end

    defp string?(resource, name) do
      attribute = Ash.Resource.Info.attribute(resource, name)
      Ash.Type.get_type(attribute.type) in [Ash.Type.String, Ash.Type.CiString]
    end

    defp filled(input, resource, action) do
      input = Map.new(input)

      Enum.reduce(action.accept, input, fn name, input ->
        if is_nil(Map.get(input, name)) and string?(resource, name) do
          Map.put(input, name, "r#{System.unique_integer([:positive])}")
        else
          input
        end
      end)
    end

    defp rows(resource, built, product) do
      fields = resource |> Ash.Resource.Info.attributes() |> Enum.map(& &1.name)

      resource
      |> Ash.read!(authorize?: false, scope: Product.scope(product, built.tenant, nil))
      |> Enum.map(&Map.take(&1, fields))
      |> Enum.sort()
    end

    defp describe({:ok, _value}), do: ":ok"
    defp describe(:ok), do: ":ok"
    defp describe({:error, error}), do: Exception.message(Ash.Error.to_error_class(error))
    defp describe(other), do: inspect(other)

    defp fail!(example, message) do
      raise ExUnit.AssertionError, message: "#{example.key}: #{message}"
    end
  end
end
