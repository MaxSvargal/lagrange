defmodule LagrangeWeb.Shell.UI.Tooltip do
  @moduledoc """
  A tooltip: `popover="manual"` content that describes its trigger.

  `ui/tooltip.js` shows it 150 ms after the pointer enters the trigger or
  focus lands in it, and hides it when both have left, or on Escape (WCAG
  1.4.13). The pointer may cross onto the tooltip without it closing. One
  script serves every browser, since `popover="hint"` is Chromium-only. The
  content is placed by CSS anchor positioning, or by `ui/placer.js` where
  that is missing.

  The trigger carries `aria-describedby`. Where the trigger wraps a
  focusable control, give the control the same `aria-describedby`, since
  a reader announces the description of the element that has focus.

  ## Example

      <.tooltip id="help">
        <.tooltip_trigger for="help-content">
          <button type="button" aria-describedby="help-content">Help</button>
        </.tooltip_trigger>
        <.tooltip_content id="help-content">More about this.</.tooltip_content>
      </.tooltip>
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @doc """
  The tooltip's root: a plain wrapper holding the trigger and the content.
  """
  attr :id, :string, required: true
  attr :class, :string, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def tooltip(assigns) do
    ~H"""
    <div
      id={@id}
      class={classes(["relative inline-block", @class])}
      data-component="tooltip"
      data-part="root"
      {@rest}
    >
      {render_slot(@inner_block)}
    </div>
    """
  end

  @doc """
  The element whose hover and focus show the content named by `:for`.

  It is the anchor the content is placed against, keyed on the content's
  id, and it names the content in `aria-describedby`.
  """
  attr :for, :string, required: true, doc: "The content's id"
  attr :class, :string, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def tooltip_trigger(assigns) do
    ~H"""
    <div
      data-part="trigger"
      data-tooltip={@for}
      aria-describedby={@for}
      style={"anchor-name: --#{@for}"}
      class={classes([@class])}
      {@rest}
    >
      {render_slot(@inner_block)}
    </div>
    """
  end

  @doc """
  The content the trigger shows.

  ## Options

  * `:id` - What the trigger's `:for` names.
  * `:side` - Where it sits against the trigger (top, right, bottom, left). Defaults to `"top"`.
  * `:align` - How it lines up with the trigger (start, center, end). Defaults to `"center"`.
  * `:side-offset` - The gap to the trigger, in pixels. Defaults to `8`.
  * `:class` - Additional CSS classes.
  """
  attr :id, :string, required: true
  attr :class, :string, default: nil
  attr :side, :string, values: ~w(top right bottom left), default: "top"
  attr :align, :string, values: ~w(start center end), default: "center"
  attr :"side-offset", :integer, default: 8, doc: "Distance from the trigger in pixels"
  attr :rest, :global
  slot :inner_block, required: true

  def tooltip_content(assigns) do
    assigns = assign(assigns, :offset, assigns[:"side-offset"])

    ~H"""
    <div
      id={@id}
      popover="manual"
      role="tooltip"
      data-part="content"
      data-anchored
      data-side={@side}
      data-align={@align}
      data-state="closed"
      style={"position-anchor: --#{@id}; --ax-side-offset: #{@offset}px"}
      class={
        classes([
          "z-50 overflow-hidden rounded-md ax-hairline border-border-translucent bg-popover px-3 py-1.5 text-sm text-popover-foreground shadow-floating-sm data-[state=open]:animate-in data-[state=open]:fade-in-0 data-[state=open]:zoom-in-95 data-[side=bottom]:slide-in-from-top-2 data-[side=left]:slide-in-from-right-2 data-[side=right]:slide-in-from-left-2 data-[side=top]:slide-in-from-bottom-2",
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
