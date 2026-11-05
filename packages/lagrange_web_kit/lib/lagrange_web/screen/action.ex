defmodule LagrangeWeb.Screen.Action do
  @moduledoc """
  An item action that runs one Ash action on the chosen records as the
  signed-in actor, and nothing else (`web-shell/FR-426`).

      defmodule MyAppWeb.Screens.Items.Archive do
        use LagrangeWeb.Screen.Action, action: :archive, confirm: "Archive this item?"
      end

      item_actions do
        action :archive, MyAppWeb.Screens.Items.Archive
      end

  The screen keys it by the action's name, so AshBackpex's `can?/3` asks
  `Ash.can?` for that action on each record and Backpex draws the control
  only where the answer is yes; a screen keying it otherwise does not
  compile. `confirm:` asks before it runs. `label:` names the control, the
  action's name by default. An update or destroy action is run.
  """
  @moduledoc tier: :extension

  use Gettext, backend: LagrangeWeb.Gettext
  use Phoenix.Component

  defmacro __using__(opts) do
    opts = Keyword.validate!(opts, [:action, :confirm, :label])
    action = opts[:action] || raise ArgumentError, "use LagrangeWeb.Screen.Action needs action:"

    label =
      opts[:label] ||
        action |> Atom.to_string() |> String.replace("_", " ") |> String.capitalize()

    quote do
      use BackpexWeb, :item_action

      @doc false
      def ash_action, do: unquote(action)

      @impl Backpex.ItemAction
      def icon(assigns, _item), do: LagrangeWeb.Screen.Action.icon(assigns)

      @impl Backpex.ItemAction
      def label(_assigns, _item), do: unquote(label)

      unquote(
        if confirm = opts[:confirm] do
          quote do
            @impl Backpex.ItemAction
            def confirm(_assigns), do: unquote(confirm)

            @impl Backpex.ItemAction
            def confirm_label(_assigns), do: unquote(label)

            @impl Backpex.ItemAction
            def cancel_label(assigns), do: Backpex.__("Cancel", assigns.live_resource)
          end
        end
      )

      @impl Backpex.ItemAction
      def handle(socket, items, _data),
        do: {:ok, LagrangeWeb.Screen.Action.run(socket, items, unquote(action))}
    end
  end

  @doc false
  def icon(assigns) do
    ~H"""
    <Backpex.HTML.CoreComponents.icon name="hero-bolt" class="h-5 w-5 cursor-pointer" />
    """
  end

  @doc false
  def run(socket, items, action) do
    actor = socket.assigns.current_user

    case Enum.reject(items, &ran?(&1, action, actor)) do
      [] -> Phoenix.LiveView.put_flash(socket, :info, gettext("Done."))
      _failed -> Phoenix.LiveView.put_flash(socket, :error, gettext("This could not be done."))
    end
  end

  defp ran?(item, action, actor) do
    case Ash.Resource.Info.action(item.__struct__, action) do
      %{type: :update} ->
        match?(
          {:ok, _},
          item |> Ash.Changeset.for_update(action, %{}, actor: actor) |> Ash.update()
        )

      %{type: :destroy} ->
        :ok == item |> Ash.Changeset.for_destroy(action, %{}, actor: actor) |> Ash.destroy()
    end
  end
end
