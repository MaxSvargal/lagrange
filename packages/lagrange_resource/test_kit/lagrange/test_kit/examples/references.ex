if Mix.env() == :test do
  defmodule Lagrange.Examples.References do
    @moduledoc """
    The `another_tenant_reference` examples (`verification/FR-1588`), for a
    domain suite with `derive:` naming `:references`: for each create and
    update, each `belongs_to` onto a tenant resource whose source attribute
    the action accepts, and each argument the product lists under
    `references/0`, one example named `another_tenant_reference/<field>`. It
    runs the generated base with only that field replaced by the value a row
    of the destination built in a second tenant holds in the attribute the
    field names (the relationship's destination attribute; for a listed
    argument the destination's primary key, or the attribute a fifth element
    of the listing names), and expects the action's invalid error on the
    field or a forbidden error, the rows of both tenants unchanged and so, for
    an update, the stored row as it was. Then, as a control, the same input
    naming a row of the destination built the same way in the base's own
    tenant must pass: a refusal of that one too proves nothing about tenants.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Generated, Given, Info, Product, Runner}

    @kind :references

    @doc false
    @spec kind() :: atom()
    def kind, do: @kind

    @doc "The derived examples of `{resource, name}` when `kinds` names `:references`."
    @spec derive({module(), atom()}, map(), [atom()], module() | nil) :: [map()]
    def derive({resource, name}, base, kinds, product) do
      action = Ash.Resource.Info.action(resource, name)

      if @kind in kinds and action.type in [:create, :update] and tenant?(resource) do
        for {field, relation, destination, attribute} <- subjects(resource, action, product) do
          meta(base, field, relation, {destination, attribute})
        end
      else
        []
      end
    end

    defp subjects(resource, action, product) do
      accepted = Map.get(action, :accept) || []
      tenant_keys = Given.tenant_keys(resource)

      attributes =
        for %{type: :belongs_to} = relationship <- Ash.Resource.Info.relationships(resource),
            relationship.source_attribute in accepted,
            relationship.source_attribute not in tenant_keys,
            tenant?(relationship.destination),
            do:
              {relationship.source_attribute, relationship.name, relationship.destination,
               relationship.destination_attribute}

      arguments =
        for listed <- Product.listed(product, :references),
            {^resource, name, argument, destination, attribute} <- [keyed(listed)],
            name == action.name,
            do: {argument, nil, destination, attribute}

      Enum.uniq_by(attributes ++ arguments, &elem(&1, 0))
    end

    # A listed argument names its destination by primary key unless a fifth
    # element names the attribute.
    defp keyed({resource, action, argument, destination}),
      do:
        {resource, action, argument, destination,
         destination |> Ash.Resource.Info.primary_key() |> List.first()}

    defp keyed({_resource, _action, _argument, _destination, _attribute} = listed), do: listed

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
        derived: {base.name, :refusal},
        run: __MODULE__,
        refusal: {:reference, field, relation, destination}
      })
      |> Map.delete(:key)
    end

    @doc "Runs derived reference example `name` of `companion` after its generated base."
    @spec run(module(), atom(), map()) :: :ok
    def run(companion, name, _context) do
      example = Info.example(companion, name)
      {:reference, field, relation, {destination, attribute}} = example.refusal
      {resource, action} = Info.subject(companion)
      product = Info.product(companion)
      built = Given.build(companion, :generated)
      base = Given.resolve(Generated.values(resource, action), [:input], built)

      other = product.tenant([])
      elsewhere = Product.scope(product, other, built.actor)
      foreign = Given.seed(destination, %{}, other)
      input = Map.put(Map.new(base.input), field, Map.get(foreign, attribute))
      update? = Ash.Resource.Info.action(resource, action).type == :update
      on = if update?, do: :row

      own_before = rows(resource, built.scope)
      other_before = rows(resource, elsewhere)
      result = Runner.raw(resource, action, %{example | values: %{input: input}, on: on}, built)
      outcome = Runner.classify(result, example.key)
      own_after = rows(resource, built.scope)
      other_after = rows(resource, elsewhere)

      cond do
        match?({:ok, _record}, outcome) ->
          fail(
            example,
            field,
            "accepted the #{attribute} of another tenant's #{inspect(destination)}, " <>
              kept(update?, field, result, built)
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
          control!(example, field, {destination, attribute}, {resource, action, input, on}, built)
      end
    end

    # The same input naming a row of this tenant, built as the foreign one was.
    defp control!(example, field, {destination, attribute}, {resource, action, input, on}, built) do
      own = Given.seed(destination, %{}, built.tenant)
      input = Map.put(input, field, Map.get(own, attribute))

      case Runner.raw(resource, action, %{example | values: %{input: input}, on: on}, built) do
        {:ok, _record} ->
          :ok

        refused ->
          fail(
            example,
            field,
            "the same input naming this tenant's #{inspect(destination)} by #{inspect(attribute)} " <>
              "is refused too, so the refusal of another tenant's proves nothing: #{inspect(refused)}"
          )
      end
    end

    defp refused?(:forbidden, _field, _relation), do: true
    defp refused?({:invalid, invalid}, field, relation), do: invalid in [field, relation]
    defp refused?(_outcome, _field, _relation), do: false

    defp kept(false, _field, {:ok, record}, _built), do: "the row written: #{inspect(record)}"

    defp kept(true, field, _result, built) do
      stored = reread(built.row, built)
      "the stored #{inspect(field)} is now #{inspect(Map.get(stored, field))}"
    end

    defp reread(%resource{} = record, built) do
      keys = Map.take(record, Ash.Resource.Info.primary_key(resource))
      Ash.get!(resource, keys, authorize?: false, scope: built.scope)
    end

    defp rows(resource, scope) do
      resource
      |> Ash.read!(authorize?: false, scope: scope)
      |> Enum.map(&Map.drop(&1, [:__meta__, :__metadata__, :aggregates, :calculations]))
      |> Enum.sort_by(&inspect(Map.get(&1, :id)))
    end

    defp fail(example, field, message),
      do: raise(ExUnit.AssertionError, message: "#{example.key}: #{inspect(field)}: #{message}")
  end
end
