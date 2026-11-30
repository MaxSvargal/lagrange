if Mix.env() == :test do
  defmodule Lagrange.Examples.RoundTrip do
    @moduledoc """
    What a resource's identities and attributes promise of its store
    (`verification/FR-1243`). `identity!/3` writes two records equal on an
    identity's keys: the second is refused on the identity in one tenant,
    and accepted in another where the identity is a tenant's own.
    `attribute!/4` is the property that a drawn value written, read back and
    cast equals the value written. Records go to a Postgres resource's table
    as seeds, to another store through the primary create action.
    """
    @moduledoc tier: :internal

    alias Ash.Resource.Info
    alias Lagrange.Examples.{Generator, Given, Product, Properties}

    @type verdict :: {atom(), :refused, :accepted | :global}

    @doc "Checks identity `identity` of `resource`; raises naming it."
    @spec identity!(module(), map(), keyword()) :: verdict()
    def identity!(resource, identity, opts \\ []) do
      product = Product.impl(opts[:product])
      tenant = product.tenant([])
      row = draw(resource, tenant)

      case write(resource, row, tenant) do
        {:ok, _first} -> :ok
        {:error, why} -> flunk(resource, identity, "the first record does not build: #{why}")
      end

      refused!(resource, identity, write(resource, other(resource, identity, row), tenant))

      if tenant_scoped?(resource, identity) do
        elsewhere = product.tenant([])

        case write(
               resource,
               moved(resource, other(resource, identity, row), elsewhere),
               elsewhere
             ) do
          {:ok, _record} -> {identity.name, :refused, :accepted}
          {:error, why} -> flunk(resource, identity, "another tenant's record is refused: #{why}")
        end
      else
        {identity.name, :refused, :global}
      end
    end

    defp refused!(resource, identity, {:ok, _second}) do
      flunk(
        resource,
        identity,
        "the store takes a second record equal on #{inspect(identity.keys)}"
      )
    end

    defp refused!(resource, identity, {:error, error}) do
      unless Enum.any?(fields(error), &(&1 in identity.keys)),
        do:
          flunk(
            resource,
            identity,
            "the second record is refused for another reason: #{inspect(error)}"
          )
    end

    @doc "The identities `identity!/3` can check: those whose keys are all attributes."
    @spec identities(module()) :: [map()]
    def identities(resource) do
      for identity <- Info.identities(resource),
          Enum.all?(identity.keys, &Info.attribute(resource, &1)),
          is_nil(identity.where),
          do: identity
    end

    @doc """
    The attributes `attribute!/4` checks: public and writable, drawable, no
    key of the row, the tenant or a parent.
    """
    @spec attributes(module()) :: [map()]
    def attributes(resource) do
      parents =
        for %{type: :belongs_to} = r <- Info.relationships(resource), do: r.source_attribute

      pinned = Given.tenant_keys(resource) ++ parents

      for attribute <- Info.public_attributes(resource),
          attribute.writable? and not attribute.primary_key?,
          attribute.name not in pinned,
          drawable?(attribute),
          do: attribute
    end

    @doc "The round-trip property of `attribute`; raises with the shrunk value."
    @spec attribute!(module(), map(), map(), keyword()) :: :ok
    def attribute!(resource, attribute, context, opts \\ []) do
      tenant = Product.impl(opts[:product]).tenant([])
      written = :counters.new(1, [])
      key = "#{inspect(resource)}.#{attribute.name}"
      refusal = {__MODULE__, key}

      Properties.check(key, Generator.field(attribute), context, &reproduce(key, &1), fn value ->
        case write(resource, row(resource, attribute, value, tenant), tenant) do
          {:ok, record} ->
            :counters.add(written, 1, 1)
            compare(attribute, value, read(resource, record, tenant))

          {:error, error} ->
            Process.put(refusal, error)
            :ok
        end
      end)

      error = Process.delete(refusal)

      if error != nil and :counters.get(written, 1) == 0 do
        raise ExUnit.AssertionError,
          message: "#{key}: no drawn value could be written: #{inspect(error)}"
      end

      :ok
    end

    defp compare(attribute, value, record) do
      back = Map.get(record, attribute.name)

      if same?(attribute, cast(attribute, value), cast(attribute, back)),
        do: :ok,
        else: {:error, "#{inspect(value)} reads back as #{inspect(back)}"}
    end

    defp same?(_attribute, same, same), do: true

    defp same?(%{type: type}, left, right)
         when not is_nil(left) and not is_nil(right),
         do: Ash.Type.equal?(type, left, right)

    defp same?(_attribute, _left, _right), do: false

    defp cast(%{type: type, constraints: constraints}, value) do
      with {:ok, value} <- Ash.Type.cast_input(type, value, constraints),
           {:ok, value} <- Ash.Type.apply_constraints(type, value, constraints) do
        value
      else
        _refused -> value
      end
    end

    defp drawable?(attribute) do
      attribute |> Generator.field() |> Enum.take(1)
      true
    rescue
      _no_generator -> false
    end

    defp draw(resource, tenant) do
      resource
      |> Generator.row(Given.references(resource, tenant))
      |> StreamData.seeded(0)
      |> Enum.at(0)
      |> Generator.unique(resource)
    end

    defp row(resource, attribute, value, tenant),
      do: resource |> draw(tenant) |> Map.put(attribute.name, value)

    # The same row with every other identity's string keys made unique again.
    defp other(resource, identity, row) do
      kept = Map.take(row, identity.keys)
      resource |> then(&Generator.unique(row, &1)) |> Map.merge(kept)
    end

    defp moved(resource, row, tenant),
      do: Map.merge(row, Given.references(resource, tenant))

    defp tenant_scoped?(resource, identity) do
      keys = Given.tenant_keys(resource)

      Enum.any?(keys, &(&1 in identity.keys)) or
        (Info.multitenancy_strategy(resource) == :attribute and not identity.all_tenants?)
    end

    defp write(resource, row, tenant) do
      if Ash.DataLayer.data_layer(resource) == AshPostgres.DataLayer,
        do: {:ok, Ash.Seed.seed!(resource, row, tenant: tenant(resource, tenant))},
        else: create(resource, row, tenant)
    rescue
      error -> {:error, error}
    end

    defp create(resource, row, tenant) do
      action = Info.primary_action!(resource, :create)

      resource
      |> Ash.Changeset.for_create(action.name, Map.take(row, action.accept),
        tenant: tenant(resource, tenant),
        authorize?: false
      )
      |> Ash.Changeset.force_change_attributes(Map.drop(row, action.accept))
      |> Ash.create()
    end

    defp read(resource, record, tenant) do
      Ash.get!(resource, Map.take(record, Info.primary_key(resource)),
        tenant: tenant(resource, tenant),
        authorize?: false
      )
    end

    defp tenant(resource, tenant),
      do: if(Info.multitenancy_strategy(resource), do: tenant.id)

    defp fields(error) do
      error
      |> Ash.Error.to_error_class()
      |> Map.get(:errors, [])
      |> Enum.flat_map(&(List.wrap(Map.get(&1, :field)) ++ List.wrap(Map.get(&1, :fields))))
    end

    defp reproduce(key, value),
      do: "Write #{inspect(value, limit: :infinity)} to #{key} and read it back."

    defp flunk(resource, identity, why) do
      raise ExUnit.AssertionError,
        message: "#{inspect(resource)}: identity #{inspect(identity.name)}: #{why}"
    end
  end
end
