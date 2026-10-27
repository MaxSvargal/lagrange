defmodule LagrangeAdminWeb.OpenAction do
  @moduledoc """
  A row's way to its record's own page, in place of Backpex's generic show:
  a link, never a write.

      defmodule LagrangeAdminWeb.ThreadLive.Open do
        use LagrangeAdminWeb.OpenAction, path: "/threads"
      end

  The link is `<path>/<id>`, plus `suffix:` when the page's route has one.
  `icon:` names the heroicon, `hero-eye` by default.
  """
  @moduledoc tier: :extension

  defmacro __using__(opts) do
    path = Keyword.fetch!(opts, :path)
    suffix = Keyword.get(opts, :suffix, "")
    icon = Keyword.get(opts, :icon, "hero-eye")

    quote do
      use BackpexWeb, :item_action

      @path unquote(path)
      @suffix unquote(suffix)
      @icon unquote(icon)

      @impl Backpex.ItemAction
      def icon(assigns, _item),
        do: LagrangeAdminWeb.OpenAction.icon(assign(assigns, :icon_name, @icon))

      @impl Backpex.ItemAction
      def label(_assigns, _item), do: "Open"

      @impl Backpex.ItemAction
      def link(_assigns, item), do: "#{@path}/#{item.id}#{@suffix}"
    end
  end

  use Phoenix.Component

  @doc false
  def icon(assigns) do
    ~H"""
    <Backpex.HTML.CoreComponents.icon
      name={@icon_name}
      class="h-5 w-5 cursor-pointer transition duration-75 hover:text-success hover:scale-110"
    />
    """
  end
end
