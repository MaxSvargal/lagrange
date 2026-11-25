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
    def row(resource, pinned \\ %{}) do
      resource
      |> Ash.Resource.Info.attributes()
      |> Enum.filter(&(&1.public? and &1.writable? and not &1.primary_key?))
      |> Map.new(&{&1.name, pinned_or(&1, pinned, [])})
      |> StreamData.fixed_map()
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
        _other -> Ash.Type.generator(type, constraints)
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
        case Map.get(row, key) do
          value when is_binary(value) ->
            Map.put(row, key, "#{value}-#{System.unique_integer([:positive])}")

          _other ->
            row
        end
      end)
    end
  end
end
