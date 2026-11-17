defmodule LagrangeWeb.Shell.ResizeHandle do
  @moduledoc """
  The Studio's one drag edge, and the owner of `.PanelResize`.

  The rail's edge and the inspection panel's (the product's `Live.Studio.Layout`)
  and the plan's (`LagrangeWeb.Shell.Plan`) all render through
  `resize_handle/1`, so the hook is declared once, in the component layer both
  of them may reference. What differs between them -- hit area, margins, the
  tier that shows them -- is each caller's `class`.
  """
  @moduledoc tier: :public
  use Phoenix.Component

  @doc """
  A drag edge on a region: `role="separator"`, focusable, bound to
  `.PanelResize`, which writes `property` on the element `target` names.
  `edge` is the side of the target the handle sits on (`inline-start`,
  `inline-end`, `block-end`), `orientation` the separator's axis.
  """
  attr :id, :string, required: true
  attr :target, :string, required: true, doc: "id of the region resized"
  attr :property, :string, required: true, doc: "the custom property written"
  attr :edge, :string, required: true
  attr :orientation, :string, default: "vertical", values: ~w(vertical horizontal)
  attr :label, :string, required: true
  attr :class, :any, default: nil
  attr :rest, :global
  slot :inner_block

  def resize_handle(assigns) do
    ~H"""
    <div
      id={@id}
      phx-hook=".PanelResize"
      data-target={@target}
      data-property={@property}
      data-edge={@edge}
      role="separator"
      aria-orientation={@orientation}
      aria-controls={@target}
      aria-label={@label}
      tabindex="0"
      class={@class}
      {@rest}
    >
      {render_slot(@inner_block)}
    </div>
    <%!-- The drag writes one custom property on the region it names and
          announces it on `lagrange:client-state`, so `Layout`'s `.ClientState`
          replays it after a patch or rejoin. Display state stays off the wire:
          no `pushEvent`, no patch, no query parameter.
          Bounds are read from `--ax-rail-w-min`/`-max` on `:root`, since
          `app.css` clamps the width, and reported as `aria-valuemin`/`-max`.
          `setPointerCapture` keeps a two-pixel handle's drag and release
          reliable wherever the pointer goes.
          Arrows along the axis step 16px; `Home`/`End` go to min/max. An arrow
          moves the handle, so `data-edge` decides whether it widens or narrows
          the region. --%>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".PanelResize">
      import hook from "@/js/studio/layout/panel_resize.js";
      export default hook;
    </script>
    """
  end
end
