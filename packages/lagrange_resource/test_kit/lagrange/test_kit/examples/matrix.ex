if Mix.env() == :test do
  defmodule Lagrange.Examples.Matrix do
    @moduledoc """
    The access matrix of a domain suite (`verification/FR-1234`): one cell
    per action, actor kind and tenant state of the product module, decided
    by `Ash.can?` and by a real call from the action's base input. A cell
    whose two answers disagree fails, naming the cell and both answers.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Generated, Given, Info, Product, Runner}

    @type cell :: {module(), atom(), atom(), atom()}

    @doc "The cells of `{resource, action}` for each actor kind and tenant state of `product`."
    @spec cells({module(), atom()}, module()) :: [cell()]
    def cells({resource, action}, product) do
      for kind <- product.actor_kinds(),
          state <- product.tenant_states(),
          do: {resource, action, kind, state}
    end

    @doc "The row key of `cell`: `Resource.action`, the kind and the state."
    @spec key(cell()) :: String.t()
    def key({resource, action, kind, state}),
      do: Enum.join([Info.key({resource, action}), kind, state], "\t")

    @doc """
    Decides `cell` through `Ash.can?` and the real call, and returns `:allow`
    or `:refuse`. Raises when the two disagree: allowed with a forbidden call,
    or refused with a call that is not forbidden or that wrote a row.
    """
    @spec decide(cell(), module()) :: :allow | :refuse
    def decide({resource, name, kind, state} = cell, product) do
      action = Ash.Resource.Info.action(resource, name)
      values = Generated.values(resource, name)
      built = Given.seeded(values, product, resource, Given.base(kind, product, state))
      values = Given.resolve(values, [:input], built)
      on = if action.type in [:update, :destroy], do: :row
      example = %{key: Info.key({resource, name}, :matrix), outcome: :ok, on: on, values: values}
      prepared = Runner.prepare(resource, action, example, built)
      can? = Ash.can?(prepared, built.actor, scope: built.scope)
      before = rows(resource, built, product)
      call = answer(Runner.action(resource, name, example, built))
      written? = rows(resource, built, product) != before

      case {can?, call, written?} do
        {true, :forbidden, _written?} ->
          disagree!(cell, "Ash.can? true, the call forbidden")

        {true, _call, _written?} ->
          :allow

        {false, :forbidden, false} ->
          :refuse

        {false, :forbidden, true} ->
          disagree!(cell, "Ash.can? false, the call forbidden but a row written")

        {false, call, _written?} ->
          disagree!(cell, "Ash.can? false, the call #{inspect(call)}")
      end
    end

    defp answer({:ok, _value}), do: :ok
    defp answer(other), do: other

    defp rows(resource, built, product) do
      fields = resource |> Ash.Resource.Info.attributes() |> Enum.map(& &1.name)

      resource
      |> Ash.read!(authorize?: false, scope: Product.scope(product, built.tenant, nil))
      |> Enum.map(&Map.take(&1, fields))
      |> Enum.sort()
    end

    defp disagree!(cell, answers) do
      raise ExUnit.AssertionError,
        message: "access matrix cell #{inspect(key(cell))}: #{answers}"
    end
  end
end
