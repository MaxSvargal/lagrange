defmodule LagrangeWeb.Shell.UI.ActionGroup do
  @moduledoc """
  Related `ActionButton`s, presented as one thing.

  It adds a `role="toolbar"` with an orientation and accessible name, and
  draws separators between members when `separated` is set.

  No roving focus: each member is an ordinary button in the Tab sequence.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @doc """
  A group of related actions.

  ## Options

  * `:orientation` - `"horizontal"` (default) or `"vertical"`
  * `:shape` - `"rect"` (default) or `"pill"`, matching the members' own shape
  * `:separated` - draw a rule between members
  * `:label` - the group's accessible name; needed in practice for a toolbar
    of icon-only actions
  * `:class` - additional classes

  ## Examples

      <.action_group label="Canvas zoom">
        <.action_button phx-click="zoom-out" aria-label="Zoom out">-</.action_button>
        <.action_button phx-click="zoom-in" aria-label="Zoom in">+</.action_button>
      </.action_group>
  """
  attr :orientation, :string, values: ~w(horizontal vertical), default: "horizontal"
  attr :shape, :string, values: ~w(rect pill), default: "rect"
  attr :separated, :boolean, default: false
  attr :flush, :boolean, default: false, doc: "Members abut, with no gap between them."
  attr :label, :string, default: nil
  attr :class, :any, default: nil
  attr :rest, :global

  slot :inner_block, required: true

  def action_group(assigns) do
    ~H"""
    <div
      role="toolbar"
      aria-orientation={@orientation}
      aria-label={@label}
      data-part="action-group"
      class={
        classes([
          "inline-flex items-center",
          !@flush && "gap-ax-75",
          # The group's corner matches its members': a pill member in a 4px
          # track would leave slivers of ground at the corners.
          @shape == "pill" && "rounded-full",
          @orientation == "vertical" && "flex-col items-stretch",
          # The separator is a border on the child, not an element between
          # children, so keyboard navigation has nothing extra to skip.
          @separated && separator_classes(@orientation),
          @class
        ])
      }
      {@rest}
    >
      {render_slot(@inner_block)}
    </div>
    """
  end

  defp separator_classes("vertical"),
    do: "gap-0 [&>*+*]:border-t [&>*+*]:border-border [&>*+*]:rounded-t-none [&>*]:rounded-b-none"

  defp separator_classes(_),
    do: "gap-0 [&>*+*]:border-l [&>*+*]:border-border [&>*+*]:rounded-l-none [&>*]:rounded-r-none"
end
