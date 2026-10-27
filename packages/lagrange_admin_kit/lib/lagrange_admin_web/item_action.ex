defmodule LagrangeAdminWeb.ItemAction do
  @moduledoc """
  An admin write: one named update action of the screen's resource, run with
  the operator as actor and a reason the operator types.

      defmodule LagrangeAdminWeb.TenantLive.Suspend do
        use LagrangeAdminWeb.ItemAction,
          action: :suspend,
          label: "Suspend",
          icon: "hero-pause-circle"
      end

  A generic action runs too: name the argument carrying the item's id with
  `item_argument:`. The reason is passed as the action's `reason` argument
  when it has one, and reaches `Lagrange.Operators.Changes.Audit` as
  `operator_reason`. Extra required fields come from `extra_fields/0`.

  `sensitive: true` asks for a fresh second factor even when the resource
  does not adopt `Lagrange.Resource.OperatorAccess`. A refused or failed write
  is reported in a flash; each item is its own action.
  """
  @moduledoc tier: :extension

  defmacro __using__(opts) do
    action = Keyword.fetch!(opts, :action)
    label = Keyword.fetch!(opts, :label)
    icon = Keyword.get(opts, :icon, "hero-bolt")
    item_argument = Keyword.get(opts, :item_argument)
    sensitive = Keyword.get(opts, :sensitive, false)

    quote do
      use BackpexWeb, :item_action

      @ash_action unquote(action)
      @label unquote(label)
      @icon unquote(icon)
      @item_argument unquote(item_argument)
      @sensitive unquote(sensitive)

      @doc "The Ash action this item action runs."
      def ash_action, do: @ash_action

      @doc "The name of the action's heroicon."
      def icon_name, do: @icon

      @doc "True when the action asks for a fresh second factor whatever its resource declares."
      def sensitive?, do: @sensitive

      @impl Backpex.ItemAction
      def icon(assigns, _item),
        do: LagrangeAdminWeb.ItemAction.icon(assign(assigns, :icon_name, @icon))

      @impl Backpex.ItemAction
      def label(_assigns, _item), do: @label

      @impl Backpex.ItemAction
      def confirm(_assigns), do: "#{@label}: say why. The reason goes into the audit log."

      defoverridable confirm: 1

      @impl Backpex.ItemAction
      def confirm_label(_assigns), do: @label

      @doc "The fields the action asks for besides the reason."
      def extra_fields, do: []

      defoverridable extra_fields: 0

      @impl Backpex.ItemAction
      def fields do
        extra_fields() ++
          [reason: %{module: Backpex.Fields.Textarea, label: "Reason", type: :string}]
      end

      @impl Backpex.ItemAction
      def changeset(change, attrs, _metadata) do
        extra = Keyword.keys(extra_fields())

        change
        |> Ecto.Changeset.cast(attrs, [:reason | extra])
        |> Ecto.Changeset.update_change(:reason, &String.trim/1)
        |> Ecto.Changeset.validate_required([:reason], message: "say why")
        |> Ecto.Changeset.validate_required(extra, message: "required")
      end

      @impl Backpex.ItemAction
      def handle(socket, items, data) do
        {reason, arguments} = Map.pop(data, :reason)

        LagrangeAdminWeb.ItemAction.run(socket, items, @ash_action, @label, reason,
          arguments: arguments,
          item_argument: @item_argument
        )
      end
    end
  end

  use Phoenix.Component

  @doc false
  def icon(assigns) do
    ~H"""
    <Backpex.HTML.CoreComponents.icon
      name={@icon_name}
      class="h-5 w-5 cursor-pointer hover:scale-110"
    />
    """
  end

  @doc false
  def run(socket, items, action, label, reason, opts \\ []) do
    actor = socket.assigns.current_user

    failed =
      for item <- items,
          {:error, error} <- [write(item, action, actor, reason, opts)],
          do: error

    socket =
      case {items, failed} do
        {[], _failed} ->
          Phoenix.LiveView.put_flash(
            socket,
            :error,
            "#{label}: nothing you may change was selected."
          )

        {_items, []} ->
          Phoenix.LiveView.put_flash(socket, :info, "#{label}: done.")

        {_items, [error | _rest]} ->
          Phoenix.LiveView.put_flash(socket, :error, "#{label} failed: #{message(error)}")
      end

    {:ok, socket}
  end

  @doc """
  Runs `action` on `item` as `actor`, with `reason` as the audit's reason and
  as the action's `reason` argument when it has one. For pages outside
  Backpex that need the result, not a flash.
  """
  @spec write(struct(), atom(), term(), String.t() | nil, keyword()) ::
          {:ok, term()} | {:error, term()}
  def write(%resource{} = item, action, actor, reason, opts \\ []) do
    context = %{operator_reason: reason}
    definition = Ash.Resource.Info.action(resource, action)

    arguments =
      opts
      |> Keyword.get(:arguments, %{})
      |> Map.new()
      |> then(&if(argument?(definition, :reason), do: Map.put(&1, :reason, reason), else: &1))

    case definition do
      %{type: :update} ->
        item
        |> Ash.Changeset.for_update(action, arguments, actor: actor, context: context)
        |> Ash.update()

      %{type: :action} ->
        arguments = Map.put(arguments, Keyword.fetch!(opts, :item_argument), item.id)

        resource
        |> Ash.ActionInput.for_action(action, arguments, actor: actor, context: context)
        |> Ash.run_action()
    end
  end

  defp argument?(action, name), do: Enum.any?(action.arguments, &(&1.name == name))

  @doc "What an operator is told about a refused or failed write."
  @spec message(term()) :: String.t()
  defdelegate message(error), to: LagrangeAdminWeb.Format, as: :error
end
