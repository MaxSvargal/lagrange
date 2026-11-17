defmodule LagrangeWeb.Shell.UI.Popover do
  @moduledoc """
  A popover: `popover="auto"` content opened by a `popovertarget` button.

  The browser does the work. The trigger opens and closes the content
  before the socket connects too; a click outside and Escape close it
  (light dismiss), and focus stays on the trigger. The content sits in the
  top layer, placed beside the trigger by CSS anchor positioning
  (`app.css`, "Anchored surfaces"), or by `ui/placer.js` where that is
  missing. `ui/events.js` writes the trigger's `aria-expanded` and the
  content's `data-state` on `beforetoggle`, and keeps both through patches.

  ## Example

      <.popover id="profile">
        <.popover_trigger for="profile-content">Open</.popover_trigger>
        <.popover_content id="profile-content" side="bottom" align="center">
          <p>View and edit your profile details</p>
        </.popover_content>
      </.popover>

  ## Component events

  * `:on-open` - Run when the content opens (`toggle`).
  * `:on-close` - Run when the content closes (`toggle`).
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @doc """
  The popover's root: a plain wrapper holding the trigger and the content.
  """
  attr :id, :string, required: true, doc: "Unique identifier for the popover"
  attr :class, :string, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def popover(assigns) do
    ~H"""
    <div
      id={@id}
      class={classes(["relative inline-block", @class])}
      data-component="popover"
      data-part="root"
      {@rest}
    >
      {render_slot(@inner_block)}
    </div>
    """
  end

  @doc """
  The button that opens and closes the content named by `:for`.

  It is the anchor the content is placed against: `anchor-name` is keyed
  on the content's id, so the trigger needs no id of its own.
  """
  attr :for, :string, required: true, doc: "The content's id"
  attr :type, :string, default: "button"
  attr :class, :string, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def popover_trigger(assigns) do
    ~H"""
    <button
      type={@type}
      popovertarget={@for}
      aria-expanded="false"
      data-part="trigger"
      style={"anchor-name: --#{@for}"}
      class={classes([@class])}
      {@rest}
    >
      {render_slot(@inner_block)}
    </button>
    """
  end

  @doc """
  The content the trigger opens.

  ## Options

  * `:id` - What the trigger's `:for` names.
  * `:side` - Where it sits against the trigger (top, right, bottom, left). Defaults to `"bottom"`.
  * `:align` - How it lines up with the trigger (start, center, end). Defaults to `"center"`.
  * `:side-offset` - The gap to the trigger, in pixels. Defaults to `8`.
  * `:open` - Open as soon as it mounts. Defaults to `false`.
  * `:on-open`, `:on-close` - An event name or a `Phoenix.LiveView.JS`.
  * `:sheet` - Below the column tier, open as a bottom sheet. Defaults to `false`.
  * `:class` - Additional CSS classes.
  """
  attr :id, :string, required: true
  attr :class, :string, default: nil
  attr :side, :string, values: ~w(top right bottom left), default: "bottom"
  attr :align, :string, values: ~w(start center end), default: "center"
  attr :"side-offset", :integer, default: 8, doc: "Distance from the trigger in pixels"
  attr :open, :boolean, default: false, doc: "Open as soon as it mounts"
  attr :sheet, :boolean, default: false, doc: "A bottom sheet below the column tier"
  attr :"on-open", :any, default: nil, doc: "Run when the content opens"
  attr :"on-close", :any, default: nil, doc: "Run when the content closes"
  attr :rest, :global
  slot :inner_block, required: true

  # An open popover is not an attribute, so a patch cannot close it.
  # `open={true}` dispatches `lagrange:show-popover` on mount and `events.js`
  # calls `showPopover()`; it never re-runs on a later patch.
  #
  # Entrance and exit are CSS transitions on `:popover-open` (`app.css`,
  # "Anchored surfaces").
  def popover_content(assigns) do
    assigns =
      assigns
      |> assign(:on_open, command(assigns[:"on-open"]))
      |> assign(:on_close, command(assigns[:"on-close"]))
      |> assign(
        :mounted,
        if(assigns.open, do: Phoenix.LiveView.JS.dispatch("lagrange:show-popover"))
      )
      |> assign(:offset, assigns[:"side-offset"])

    ~H"""
    <div
      id={@id}
      popover="auto"
      role="dialog"
      data-part="content"
      data-anchored
      data-sheet={@sheet}
      data-side={@side}
      data-align={@align}
      data-state="closed"
      data-on-open={@on_open}
      data-on-close={@on_close}
      phx-mounted={@mounted}
      style={"position-anchor: --#{@id}; --ax-side-offset: #{@offset}px"}
      class={
        classes([
          "z-50 w-72 rounded-md ax-hairline border-border-translucent bg-popover p-4 text-popover-foreground shadow-floating-md",
          @class
        ])
      }
      {@rest}
    >
      {render_slot(@inner_block)}
    </div>
    """
  end
end
