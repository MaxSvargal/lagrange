defmodule LagrangeWeb.Shell.UI.ScrollArea do
  @moduledoc """
  A vertically scrolling area with a styled scrollbar.

  ## Examples:

      <.scroll_area class="h-[200px]">
        <div class="p-4">
          <h4 class="mb-4 text-sm font-medium leading-none">Tags</h4>
          <%= for tag <- 1..50 do %>
            <div class="text-sm">
              v1.2.0-beta.<%= tag %>
            </div>
            <.separator class="my-2" />
          <% end %>
        </div>
      </.scroll_area>
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @doc """
  Renders a custom scrollable area.

  ## Options

  * `:class` - Additional CSS classes (a string or a list) for the outer box

  `{@rest}` goes on the viewport (the middle box), not the outer one: an `id`
  or `data-part` given to a scroll area names the element that scrolls, and
  the outer box is `overflow-hidden`. The scrollbar is styled by `app.css`.
  """
  attr :class, :any, default: nil
  attr :rest, :global
  slot :inner_block

  def scroll_area(assigns) do
    ~H"""
    <div class={classes(["relative flex flex-col overflow-hidden", @class])}>
      <div
        class="ax-focus-room rounded-[inherit] h-full min-h-0 w-full flex-1 overflow-y-auto overflow-x-hidden"
        {@rest}
      >
        <div style="min-width: 100%;">
          {render_slot(@inner_block)}
        </div>
      </div>
    </div>
    """
  end
end
