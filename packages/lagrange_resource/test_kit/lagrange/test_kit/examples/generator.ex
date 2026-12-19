if Mix.env() == :test do
  defmodule Lagrange.Examples.Generator do
    @moduledoc """
    Generators derived from a resource's declarations on `Ash.Generator`'s
    type generators (`verification/FR-017`): an attribute or argument from its
    type and constraints, a row with its identity attributes unique to the
    draw, and an action's input over what it accepts. A `pinned` value, such as
    the tenant key or a required parent, is drawn as itself.
    """
    @moduledoc tier: :internal

    @last_second 4_102_444_799

    # Types that implement no `generator/1` but hold a value of a type that
    # does: each is drawn from that underlying type and its constraints. An
    # encrypted secret is a string in memory; only its stored form is
    # ciphertext. A type not named here and implementing no generator stays
    # ungenerable, and its action is reported unbuildable (`verification/FR-059`).
    @underlying %{AshSandbox.EncryptedSecret => {Ash.Type.String, [min_length: 1]}}

    @doc """
    The generator of `type` with `constraints`: the type's own, or for a type
    in the kit's table of underlying types, its underlying type's. Raises as
    `Ash.Type.generator/2` does for a type with neither.
    """
    @spec of(Ash.Type.t(), keyword()) :: StreamData.t(term())
    def of(type, constraints) do
      case Map.fetch(@underlying, type) do
        {:ok, {underlying, underlying_constraints}} ->
          Ash.Type.generator(underlying, underlying_constraints)

        :error ->
          Ash.Type.generator(type, constraints)
      end
    end

    @doc """
    `Ash.Generator` overrides for the `fields` of `resource`, by name: each
    field whose type draws from its underlying type (`Ash.Generator` calls the
    type's own `generator/1`, which such a type does not implement), then each
    the package draws itself (`config :lagrange_engine, Lagrange.Examples,
    fields:`).
    """
    @spec borrowed(module(), [map()]) :: %{optional(atom()) => StreamData.t(term()) | term()}
    def borrowed(resource, fields) do
      underlying =
        for %{name: name, type: type, constraints: constraints} <- fields,
            Map.has_key?(@underlying, type),
            into: %{},
            do: {name, of(type, constraints)}

      names = Enum.map(fields, & &1.name)
      Map.merge(underlying, Map.take(drawn(resource), names))
    end

    @doc """
    `attributes`, the overrides of a seed of `resource`, with each attribute
    it leaves unset that `borrowed/2` draws given that draw.
    """
    @spec unset(map(), module()) :: map()
    def unset(attributes, resource) do
      fields =
        resource
        |> Ash.Resource.Info.attributes()
        |> Enum.reject(&Map.has_key?(attributes, &1.name))

      resource |> borrowed(fields) |> Map.merge(attributes)
    end

    # The fields of `resource` its package draws itself, because their type
    # admits values the resource refuses: a model name a catalog must hold, an
    # effort a port must rank. `config :lagrange_engine, Lagrange.Examples,
    # fields: Module` names the package's module; `Module.fields(resource)`
    # returns a map of field to a generator or a value, empty for a resource it
    # does not draw.
    defp drawn(resource) do
      case Keyword.get(Lagrange.Examples.Fakes.options(), :fields) do
        nil -> %{}
        module -> Map.new(module.fields(resource))
      end
    end

    @doc false
    @spec field(map()) :: StreamData.t(term())
    def field(%{type: type, constraints: constraints} = field) do
      values =
        type
        |> values(constraints)
        |> StreamData.filter(&(not blank?(type, &1, constraints)))

      if Map.get(field, :allow_nil?, true),
        do: StreamData.one_of([StreamData.constant(nil), values]),
        else: values
    end

    @doc """
    A row of `resource`: each public writable attribute drawn by `field/1`,
    `pinned` ones as given. `unique/2` makes it seedable beside earlier draws.
    """
    @spec row(module(), map()) :: StreamData.t(map())
    def row(resource, pinned \\ %{}), do: resource |> fields(pinned, []) |> StreamData.fixed_map()

    @doc """
    A row of `resource` with its lines (`verification/FR-10454`): one to
    three rows of each of its `lines/1`, without the keys `Given.document/3`
    fills.
    """
    @spec document(module(), map()) :: StreamData.t(map())
    def document(resource, pinned \\ %{}) do
      resource
      |> lines()
      |> Map.new(fn line ->
        filled = [line.destination_attribute | filled(line.destination)]
        rows = line.destination |> fields(%{}, filled) |> StreamData.fixed_map()
        {line.name, StreamData.list_of(rows, min_length: 1, max_length: 3)}
      end)
      |> Map.merge(fields(resource, pinned, []))
      |> StreamData.fixed_map()
    end

    @doc "The `has_many` relationships of `resource` whose rows cannot exist without it."
    @spec lines(module()) :: [Ash.Resource.Relationships.HasMany.t()]
    def lines(resource) do
      for %{type: :has_many, destination: destination} = line <-
            Ash.Resource.Info.relationships(resource),
          destination != resource and is_nil(line.manual) and not line.no_attributes?,
          %{allow_nil?: false} <-
            [Ash.Resource.Info.attribute(destination, line.destination_attribute)],
          do: line
    end

    defp fields(resource, pinned, skipped) do
      resource
      |> Ash.Resource.Info.attributes()
      |> Enum.filter(
        &(&1.public? and &1.writable? and not &1.primary_key? and &1.name not in skipped)
      )
      |> Map.new(&{&1.name, pinned_or(&1, pinned, [])})
    end

    defp filled(resource) do
      parents =
        for %{type: :belongs_to, allow_nil?: false, source_attribute: name} <-
              Ash.Resource.Info.relationships(resource),
            do: name

      Lagrange.Examples.Given.tenant_keys(resource) ++ parents
    end

    @doc false
    @spec input(module(), atom(), map(), %{optional(atom()) => [term()]}) ::
            StreamData.t(map())
    def input(resource, action, pinned \\ %{}, literals \\ %{}) do
      action = Ash.Resource.Info.action(resource, action)

      accepted =
        for name <- Map.get(action, :accept) || [],
            attribute = Ash.Resource.Info.attribute(resource, name),
            do: required(attribute, action)

      arguments = Enum.filter(action.arguments, & &1.public?)

      (accepted ++ arguments)
      |> Map.new(&{&1.name, pinned_or(&1, pinned, Map.get(literals, &1.name, []))})
      |> StreamData.fixed_map()
    end

    @doc false
    @spec identity_keys(module()) :: [atom()]
    def identity_keys(resource) do
      resource |> Ash.Resource.Info.identities() |> Enum.flat_map(& &1.keys) |> Enum.uniq()
    end

    defp pinned_or(field, pinned, literals) do
      case Map.fetch(pinned, field.name) do
        {:ok, value} ->
          StreamData.constant(value)

        :error when literals == [] ->
          field(field)

        :error ->
          StreamData.one_of([StreamData.member_of(literals), field(field)])
      end
    end

    defp required(attribute, %{allow_nil_input: allow, require_attributes: require}) do
      cond do
        attribute.name in allow -> %{attribute | allow_nil?: true}
        attribute.name in require -> %{attribute | allow_nil?: false}
        true -> attribute
      end
    end

    defp required(attribute, _action), do: attribute

    defp values(type, constraints) do
      case Ash.Type.storage_type(type, constraints) do
        :utc_datetime_usec -> instants(:microsecond)
        :utc_datetime -> instants(:second)
        _other -> of(type, constraints)
      end
    end

    defp instants(precision) do
      StreamData.map(StreamData.integer(0..@last_second), fn second ->
        second |> DateTime.from_unix!() |> DateTime.truncate(precision) |> precise(precision)
      end)
    end

    defp precise(datetime, :microsecond), do: %{datetime | microsecond: {0, 6}}
    defp precise(datetime, :second), do: datetime

    defp blank?(type, value, constraints) do
      with {:ok, value} <- Ash.Type.cast_input(type, value, constraints),
           {:ok, nil} <- Ash.Type.apply_constraints(type, value, constraints) do
        true
      else
        _ -> value == nil
      end
    end

    @doc false
    @spec unique(map(), module()) :: map()
    def unique(row, resource) do
      resource
      |> identity_keys()
      |> Enum.reduce(row, fn key, row ->
        with value when is_binary(value) <- Map.get(row, key),
             %{type: type} when type in [Ash.Type.String, Ash.Type.CiString] <-
               Ash.Resource.Info.attribute(resource, key) do
          Map.put(row, key, "#{value}-#{Lagrange.Examples.Given.unique_suffix()}")
        else
          _other -> row
        end
      end)
    end
  end
end
