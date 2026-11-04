defmodule LagrangeWeb.Screen.Delete do
  @moduledoc """
  A screen's delete control (`web-shell/FR-414`): Backpex's, except that
  each record is destroyed through the resource's destroy action as the
  signed-in actor with its policies applied, so a record the policy
  forbids stays whatever the control showed. `LagrangeWeb.Screen` puts it
  in place of Backpex's own delete on every screen.
  """
  @moduledoc tier: :internal

  use BackpexWeb, :item_action

  alias Backpex.ItemActions.Delete

  @impl Backpex.ItemAction
  defdelegate icon(assigns, item), to: Delete

  @impl Backpex.ItemAction
  defdelegate label(assigns, item), to: Delete

  @impl Backpex.ItemAction
  defdelegate confirm(assigns), to: Delete

  @impl Backpex.ItemAction
  defdelegate confirm_label(assigns), to: Delete

  @impl Backpex.ItemAction
  defdelegate cancel_label(assigns), to: Delete

  @impl Backpex.ItemAction
  def handle(socket, items, _data) do
    live_resource = socket.assigns.live_resource
    actor = socket.assigns.current_user

    {deleted, kept} =
      Enum.split_with(items, &(Ash.destroy(&1, actor: actor, authorize?: true) == :ok))

    Enum.each(deleted, &live_resource.on_item_deleted(socket, &1))

    socket
    |> clear_flash()
    |> flash(live_resource, deleted, kept)
    |> ok()
  end

  defp flash(socket, live_resource, [_item], []),
    do:
      put_flash(
        socket,
        :info,
        Backpex.__(
          {"%{resource} has been deleted successfully.",
           %{resource: live_resource.singular_name()}},
          live_resource
        )
      )

  defp flash(socket, live_resource, deleted, []),
    do:
      put_flash(
        socket,
        :info,
        Backpex.__(
          {"%{count} %{resources} have been deleted successfully.",
           %{resources: live_resource.plural_name(), count: length(deleted)}},
          live_resource
        )
      )

  defp flash(socket, live_resource, _deleted, kept),
    do:
      put_flash(
        socket,
        :error,
        Backpex.__(
          {"An error occurred while deleting %{count} %{resources}!",
           %{resources: live_resource.plural_name(), count: length(kept)}},
          live_resource
        )
      )
end
