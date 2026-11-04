defmodule LagrangeWeb.Shell.Canvas do
  @moduledoc """
  The one pan-and-zoom surface every canvas item lives on.
  The items, the layers over them and what floats above the surface are the
  product's slots; the geometry is `LagrangeWeb.Shell.Canvas.Presenter`.
  """
  @moduledoc tier: :public
  use Phoenix.Component

  attr :viewport, :map, required: true
  attr :veiled?, :boolean, default: false, doc: "hides the surface while a message stands in"
  attr :rest, :global

  slot :inner_block, doc: "what pans and zooms: the items and the layers over them"
  slot :overlay, doc: "what stays put above the surface"

  def canvas(assigns) do
    ~H"""
    <%!-- No rounded corners and no border.
            The canvas is flush with the region it fills — it meets the sidebar
            on one edge and the viewport on the other three, and a card's
            outline drawn along a viewport edge reads as a rendering artefact
            rather than as a boundary. `border-l` is left to the sidebar, which
            owns the one edge that separates two things. --%>
    <section
      id="studio-canvas"
      data-part="canvas"
      phx-hook=".Viewport"
      data-viewport-x={@viewport.x}
      data-viewport-y={@viewport.y}
      data-viewport-zoom={@viewport.zoom}
      class={
        [
          # ⚠️ `bg-canvas`, not `bg-muted`: `bg-muted` is equal to a skeleton
          # bar drawn on it. This ground stays below every plane an
          # item can draw itself with.
          "relative h-full min-h-[24rem] w-full overflow-hidden bg-canvas touch-none",
          # `studio-ui-polish`: a pan across a surface full of text would
          # otherwise paint a selection over every frame it crosses.
          # `data-panning` is written only for the gesture, so text on a card
          # is still selectable at rest.
          "data-[panning]:select-none"
        ]
      }
      {@rest}
    >
      <div
        id="studio-canvas-surface"
        data-part="canvas-surface"
        class={[
          "absolute left-0 top-0 origin-top-left will-change-transform",
          @veiled? && "invisible"
        ]}
      >
        {render_slot(@inner_block)}
      </div>
      {render_slot(@overlay)}
    </section>
    <%!-- The pan/zoom half. Two halves, on purpose, and the split is
          `contracts/canvas-viewport.md`'s: the *displayed* position updates
          every frame here, client-side, because `SC-010`'s 16 ms budget is a
          rendering property and not a round-trip property; only the **address**
          lags, on a trailing debounce, and catches up once input settles. Every
          pixel of a drag becoming a `push_patch` is exactly the frame-budget
          violation `SC-010` forbids. --%>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".Viewport">
      import hook from "@/js/studio/canvas/viewport.js";
      export default hook;
    </script>
    """
  end
end
