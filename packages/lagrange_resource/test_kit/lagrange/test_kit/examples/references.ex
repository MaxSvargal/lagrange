if Mix.env() == :test do
  defmodule Lagrange.Examples.References do
    @moduledoc """
    The `another_tenant_reference` examples (`verification/FR-1588`), for a
    domain suite with `references: true`: for each create and update, each
    `belongs_to` onto a tenant resource whose source attribute the action
    accepts, and each argument the product lists under `references/0`, one
    example named `another_tenant_reference/<field>`. It runs the generated
    base with only that field replaced by the id of a row of the destination
    built in a second tenant, and expects the action's invalid error on the
    field or a forbidden error, the rows of both tenants unchanged and so,
    for an update, the stored row as it was.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Given, Product, Runner}

    @doc "Whether `example` is one this module derives and runs."
    @spec derived?(map()) :: boolean()
    def derived?(%{derived: {_base, {:reference, _field, _relation, _destination}}}), do: true
    def derived?(_example), do: false

    @doc "The `another_tenant_reference` examples of `action` of `resource`."
    @spec derive(module(), struct(), map(), module()) :: [map()]
    def derive(resource, %{type: type} = action, base, product)
        when type in [:create, :update] do
      if tenant?(resource),
        do:
          for(
            {field, relation, destination} <- subjects(resource, action, product),
            do: meta(base, field, relation, destination)
          ),
        else: []
    end

    def derive(_resource, _action, _base, _product), do: []

    defp subjects(resource, action, product) do
      accepted = Map.get(action, :accept) || []
      tenant_keys = Given.tenant_keys(resource)

      attributes =
        for %{type: :belongs_to} = relationship <- Ash.Resource.Info.relationships(resource),
            relationship.source_attribute in accepted,
            relationship.source_attribute not in tenant_keys,
            tenant?(relationship.destination),
            do: {relationship.source_attribute, relationship.name, relationship.destination}

      arguments =
        for {^resource, name, argument, destination} <- Product.references(product),
            name == action.name,
            do: {argument, nil, destination}

      Enum.uniq_by(attributes ++ arguments, &elem(&1, 0))
    end

    defp tenant?(resource) do
      Ash.Resource.Info.resource?(resource) and
        (Ash.Resource.Info.multitenancy_strategy(resource) != nil or
           Given.tenant_keys(resource) != [])
    end

    defp meta(base, field, relation, destination) do
      base
      |> Map.merge(%{
        name: :"another_tenant_reference/#{field}",
        outcome: {:invalid, field},
        setup?: false,
        derived: {base.name, {:reference, field, relation, destination}}
      })
      |> Map.delete(:key)
    end

    @doc "Runs derived reference example `example` of `subject` on `built`."
    @spec run(module(), {module(), atom()}, map(), map()) :: :ok
    def run(companion, {resource, name}, example, built) do
      {_base, {:reference, field, relation, destination}} = example.derived
      product = Product.impl(companion)
      action = Ash.Resource.Info.action(resource, name)

      other = Product.tenant(product)
      elsewhere = Product.scope(product, other, nil)
      own = Product.scope(product, built.tenant, nil)
      foreign = Given.seed(destination, %{}, other, product)
      input = example.values |> Map.get(:input, %{}) |> Map.new() |> Map.put(field, foreign.id)
      update? = action.type == :update

      own_before = rows(resource, own)
      other_before = rows(resource, elsewhere)
      result = Runner.call(resource, action, put_in(example.values[:input], input), built)
      outcome = Runner.classify(result, example.key)
      own_after = rows(resource, own)
      other_after = rows(resource, elsewhere)

      cond do
        match?({:ok, _record}, outcome) ->
          fail(
            example,
            field,
            "accepted the id of another tenant's #{inspect(destination)}, " <>
              kept(update?, field, result, built, own)
          )

        not refused?(outcome, field, relation) ->
          fail(
            example,
            field,
            "expected the invalid error on #{inspect(field)} or forbidden, got #{inspect(result)}"
          )

        other_after != other_before ->
          fail(
            example,
            field,
            "refused, yet a row was written in the other tenant: #{inspect(other_after -- other_before)}"
          )

        own_after != own_before ->
          fail(
            example,
            field,
            "refused, yet this tenant's rows changed: #{inspect(own_after -- own_before)}"
          )

        true ->
          :ok
      end
    end

    defp refused?(:forbidden, _field, _relation), do: true
    defp refused?({:invalid, invalid}, field, relation), do: invalid in [field, relation]
    defp refused?(_outcome, _field, _relation), do: false

    defp kept(false, _field, {:ok, record}, _built, _scope),
      do: "the row written: #{inspect(record)}"

    defp kept(false, _field, result, _built, _scope), do: "the call answered #{inspect(result)}"

    defp kept(true, field, _result, %{row: %resource{} = record}, scope) do
      keys = Map.take(record, Ash.Resource.Info.primary_key(resource))
      stored = Ash.get!(resource, keys, authorize?: false, scope: scope)
      "the stored #{inspect(field)} is now #{inspect(Map.get(stored, field))}"
    end

    defp rows(resource, scope) do
      fields = resource |> Ash.Resource.Info.attributes() |> Enum.map(& &1.name)

      resource
      |> Ash.read!(authorize?: false, scope: scope)
      |> Enum.map(&Map.take(&1, fields))
      |> Enum.sort()
    end

    defp fail(example, field, message),
      do: raise(ExUnit.AssertionError, message: "#{example.key}: #{inspect(field)}: #{message}")
  end
end
