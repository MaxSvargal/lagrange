defmodule LagrangeAdminWeb.LiveResource do
  @moduledoc """
  The base of every admin screen over an Ash resource: `AshBackpex.LiveResource`
  with the admin's rules on top. The actor is the signed-in operator, assigned
  as `current_user` by `LagrangeAdminWeb.OperatorAuth`.

    * `can?/3` is `false` for `:delete`, `:edit` and `:new` whatever the
      policies say; every write is a named item action run as the resource's
      own action.
    * An item action's button shows when the operator could run it once
      stepped up; `LagrangeAdminWeb.ScreenGuard` asks for the step-up on click.
    * A screen may define `offer?(action, item)` to leave an action off a row
      it cannot apply to.
    * A screen is declared in `LagrangeAdminWeb.Pages`, or, for a product's
      screen under its root's `Product` namespace, in its
      `LagrangeAdminWeb.ProductAdmin` declaration, which mounts it and lists it
      in the sidebar; an undeclared one fails compilation (`admin-console/FR-058`).
  """
  @moduledoc tier: :extension

  @refused [:delete, :edit, :new]

  defmacro __using__(_opts) do
    quote do
      use AshBackpex.LiveResource

      # Runs after ash_backpex's `__before_compile__`, overriding via `super`.
      @before_compile LagrangeAdminWeb.LiveResource
      @after_verify LagrangeAdminWeb.LiveResource
      @behaviour LagrangeAdminWeb.LiveResource
    end
  end

  @doc "Whether the item action `action` is offered on the row `item`."
  @callback offer?(action :: atom(), item :: struct()) :: boolean()
  @optional_callbacks offer?: 2

  @doc false
  def __after_verify__(module) do
    unless module in LagrangeAdminWeb.Pages.live_resource_modules() do
      raise ArgumentError,
            "#{inspect(module)} uses LagrangeAdminWeb.LiveResource but has no entry in " <>
              "#{declaration(module)}, so it is neither mounted nor listed in the sidebar"
    end

    :ok
  end

  defp declaration(module) do
    case Module.split(module) do
      ["LagrangeAdminWeb" | _] ->
        "LagrangeAdminWeb.Pages"

      _ ->
        "the product's admin declaration (#{inspect(LagrangeAdminWeb.ProductAdmin.Info.configured())}) " <>
          "or LagrangeAdminWeb.Pages"
    end
  end

  defmacro __before_compile__(env) do
    offered =
      if Module.defines?(env.module, {:offer?, 2}),
        do: quote(do: is_nil(var!(item)) or offer?(var!(action), var!(item))),
        else: true

    quote do
      defoverridable can?: 3, item_actions: 1

      @impl Backpex.LiveResource
      def can?(_assigns, action, _item) when action in unquote(@refused), do: false

      def can?(assigns, action, item) when action in [:index, :show],
        do: super(assigns, action, item)

      # Step-up is asked for on click, so a stale one must not hide the button.
      def can?(assigns, var!(action), var!(item)),
        do:
          unquote(offered) and
            super(LagrangeAdminWeb.StepUp.assume_fresh(assigns), var!(action), var!(item))

      @impl Backpex.LiveResource
      def item_actions(defaults) do
        defaults |> super() |> Keyword.drop([:delete, :edit])
      end
    end
  end
end
