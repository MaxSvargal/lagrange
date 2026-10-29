defmodule LagrangeWeb.Shell.Layout do
  @moduledoc """
  The studio surface's frame (`studio/FR-035`): the one `<div id="studio">`,
  the rail and its resize edge, the workspace column with its header and the
  arrangement card, the inspector's column, and the hooks that own the
  surface's client-only display state. Everything drawn inside is a slot.

  ⚠️ The `.ClientState` hook stays here: a `.` hook name resolves against
  the declaring module, so the rail would reset on every patch elsewhere.

  Press-drawn controls name `LagrangeWeb.Shell.Layout.Optimistic`; draft fields `.Draft`.
  """
  @moduledoc tier: :extension
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  import LagrangeWeb.Shell.CoreComponents, only: [icon: 1]

  alias LagrangeWeb.Shell.CapabilityTier
  alias LagrangeWeb.Shell.Live.ClientScope
  alias LagrangeWeb.Shell.Rail
  alias LagrangeWeb.Shell.ResizeHandle
  alias LagrangeWeb.Shell.Tiers
  alias LagrangeWeb.Shell.UI.Button
  alias Phoenix.LiveView.JS

  attr(:locale, :atom, default: nil, doc: "The language the surface states it renders in.")

  attr(:view, :atom,
    default: nil,
    doc: "The open workspace view, stated on the root and the card."
  )

  attr(:arrangement, :atom, required: true, doc: "Which arrangement the card holds.")
  attr(:busy?, :boolean, default: false, doc: "Whether the card's content is still being read.")

  attr(:capability_tier, :any,
    default: nil,
    doc: "The session's tier, kept current by its reporter."
  )

  attr(:client_scope, :map,
    default: nil,
    doc: "The person and workspace the browser keys its display choices by."
  )

  attr(:client_project, :string,
    default: nil,
    doc: "The open project's id, which scopes the code tree's folds."
  )

  slot(:before, doc: "Hidden machinery at the surface root, such as an upload form.")
  slot(:rail, required: true, doc: "The rail, the row's first member.")
  slot(:notice, doc: "A notice above the header.")
  slot(:header, doc: "The header, flash and connection indication.")
  slot(:card, doc: "The arrangement drawn on the card.")

  slot(:inspector,
    doc: """
    The inspection panel, floated over the card in a dock with its resize edge
    (`studio/FR-530/S2`). The dock renders only with it, so a handle never
    resizes nothing.
    """
  )

  slot(:overlays, doc: "Fixed overlays mounted outside the panned arrangement.")

  slot(:menu,
    doc: """
    The product's items in the phone menu bar, after Chat, History and Edits.
    Its argument is the bar's item class.
    """
  )

  def layout(assigns) do
    ~H"""
    <%!-- A row, not a column: the rail reaches the top of the surface and the
          workspace's chrome starts where the workspace does. `relative`
          positions the rail's base-tier overlay. The chrome ground is
          `bg-sidebar`; the rail and the header paint none of their own.
          `data-view` is here as well as on the card, so a rule can select the
          chrome by view without `:has()`. `lang` because a language switch
          does not re-render the root layout (`studio/FR-190`). --%>
    <div
      id="studio"
      lang={@locale}
      phx-hook=".ClientState"
      data-guides
      {ClientScope.attributes(%{client_scope: @client_scope})}
      data-client-project={@client_project}
      class={
        # ⚠️ `h-dvh`, not `h-screen`: `100vh` on mobile is the viewport with
        # its toolbars retracted, so the document would scroll by the toolbar's
        # height.
        # `overflow-clip`: a sheet or dock moved out of view by `translate`
        # must not widen or lengthen the page.
        "relative flex h-dvh overflow-clip bg-sidebar"
      }
      data-view={@view}
      data-arrangement={@arrangement}
    >
      <%!-- `studio/FR-170`. The only source of `"capability-tier:viewport"`;
            without it a builder who drags the window across 1024px keeps the
            tier they connected at. `hidden` is safe: the hook reads
            `window.innerWidth` and never measures itself. One per page. --%>
      <div id="studio-error-reporter" phx-hook=".ErrorReporter" hidden></div>
      <CapabilityTier.viewport_reporter
        id="studio-capability-tier"
        tier={@capability_tier}
        class="hidden"
      />
      {render_slot(@before)}
      {render_slot(@rail)}
      <%!-- `studio/FR-038`. The rail's edge, a sibling of the `<aside>` so it
            sits on the boundary it moves. The width is client-owned
            (`027-FR-010`), written as `--ax-rail-w` and clamped in `app.css`;
            `hidden` at the base tier, where the rail is an overlay. --%>
      <ResizeHandle.resize_handle
        id="studio-rail-resize"
        data-part="rail-resize"
        target="studio-sidebar"
        property="--ax-rail-w"
        edge="inline-end"
        label={gettext("Resize the navigation column")}
        class={
          [
            # ⚠️ **The hit area is not the line.** The element is `w-ax-200`, a
            # target a pointer can land on before `setPointerCapture` takes over;
            # the one-pixel rule is the `after:` pseudo-element down its middle.
            #
            # ⚠️ `-mx-ax-85` cancels the handle's width, so it overlaps the
            # boundary instead of inserting a gutter. `-mx-ax-75` leaves a strip
            # of shell ground that reads as a black rule beside the card.
            "relative z-20 hidden w-ax-200 shrink-0 cursor-col-resize touch-none select-none",
            "-mx-ax-85 bg-transparent",
            "after:absolute after:inset-y-0 after:left-1/2 after:w-px after:-translate-x-1/2",
            "after:bg-transparent after:transition-colors after:content-['']",
            "hover:after:bg-border data-[dragging]:after:bg-ring",
            "focus-visible:after:bg-ring focus-visible:outline-none",
            # Laid out in both states at the column tier, so the row's
            # geometry does not step when the column eases shut; collapsed it
            # is only invisible, which also takes it out of reach.
            Tiers.at(:columns, ["block", "peer-data-[state=collapsed]:invisible"])
          ]
        }
      />
      <Rail.rail_expand_trigger />
      <%!-- The workspace column. The gutter is on the wrapper below, not inside
            the card: padding outside the card lets the ground around it show. --%>
      <div data-part="workspace-column" class="flex min-h-0 min-w-0 flex-1 flex-col">
        <%!-- The one control drawn outside the rail. Below the column tier the
              rail is a dismissed overlay, so its opener cannot be inside it;
              not in the header, because the landing draws no header bar. --%>
        <div
          :if={@arrangement != :project}
          class={[
            "flex shrink-0 items-center px-ax-300 pt-ax-100",
            Tiers.at(:columns, "hidden")
          ]}
        >
          <Rail.rail_overlay_trigger />
        </div>

        {render_slot(@notice)}
        {render_slot(@header)}

        <%!-- ⚠️ `min-h-0` lets this column shrink, so the chrome never
              scrolls off screen; `pb` only, the header row has `py`. --%>
        <div class="relative flex min-h-0 min-w-0 flex-1 flex-col pr-ax-100 pb-ax-100">
          <%!-- The card every arrangement is drawn on, keeping its own scroll.
                No border: elevation alone (`shadow-ground`) separates it, and a
                shadow-drawn corner needs `rounded-xl`. `bg-canvas` sits one
                rung above the chrome. --%>
          <div
            id="studio-arrangement"
            aria-busy={@busy? && "true"}
            class="flex min-h-0 min-w-0 flex-1 flex-col overflow-auto rounded-xl bg-canvas shadow-ground"
            data-arrangement={@arrangement}
            data-view={@view}
          >
            {render_slot(@card)}
          </div>
          <.inspector_dock
            :if={@arrangement == :project or @inspector != []}
            filled={@inspector != []}
          >
            {render_slot(@inspector)}
          </.inspector_dock>
        </div>
        <%!-- `studio/FR-532/S1`: below the column tier the open project's
              chat, history and editor are sheets over the canvas, each opened
              from this menu bar and closed by a swipe down. --%>
        <nav
          :if={@arrangement == :project}
          data-part="bottom-bar"
          aria-label={gettext("Workspace")}
          class={[
            "ax-bottom-bar flex shrink-0 items-start justify-around",
            Tiers.at(:columns, "hidden")
          ]}
        >
          <Rail.rail_sheet_toggles item_class={menu_item_class()} />
          <button
            id="studio-inspector-sheet-toggle"
            type="button"
            aria-controls="studio-inspector-dock"
            phx-click={show_editor()}
            data-part="inspector-sheet-toggle"
            class={menu_item_class()}
          >
            <.icon name="lucide-sliders-horizontal" class="size-5" />
            <span>{gettext("Edits")}</span>
          </button>
          {render_slot(@menu, menu_item_class())}
        </nav>
      </div>
    </div>

    {render_slot(@overlays)}

    <%!-- The one owner of client-only display state, kept off the server and
          the address. A hook, not `JS.toggle_attribute/1` alone: the patcher
          resets server-rendered attributes on every patch and rejoin, so the
          hook re-applies the builder's choice. Controls dispatch
          `axonn:client-state`; choices are kept per person and workspace in
          `localStorage` (studio/FR-333). --%>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".ClientState">
      import hook from "@/js/studio/layout/client_state.js";
      export default hook;
    </script>
    <%!-- A card select, a view switch or a directory expand, drawn at the
          press and settled on the server's reply (studio/FR-334). --%>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".Optimistic">
      import hook from "@/js/studio/optimistic_hook.js";
      export default hook;
    </script>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".Draft">
      import hook from "@/js/studio/draft/draft_hook.js";
      export default hook;
    </script>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".ErrorReporter">
      import hook from "@/js/studio/error_reporter.js";
      export default hook;
    </script>
    """
  end

  defp menu_item_class do
    "ax-menu-item flex min-w-0 flex-1 flex-col items-center gap-ax-25 rounded-lg py-ax-75 text-muted-foreground ax-focus"
  end

  defp show_editor do
    [{"studio-sidebar", "data-rail", "closed"}, {"studio-inspector-dock", "data-dock", "open"}]
    |> Enum.reduce(%JS{}, fn {target, attribute, value}, js ->
      JS.dispatch(js, "axonn:client-state",
        to: "#studio",
        detail: %{target: target, attribute: attribute, values: [value]}
      )
    end)
  end

  attr(:filled, :boolean, required: true)
  slot(:inner_block, required: true)

  # `studio/FR-530/S2`, `studio/FR-531/S1`: the editor floats over the card on
  # the right and slides in; a resize released below half its minimum collapses
  # it to the toolbar, which brings it back. Empty, it is out of view and draws
  # no resize handle, there being no panel to resize; a canvas
  # selection marks it `data-pending` so it slides in before the server
  # answers. Geometry and motion: `app.css`.
  defp inspector_dock(assigns) do
    ~H"""
    <div
      id="studio-inspector-dock"
      data-part="inspector-dock"
      data-dock="open"
      data-client-state="inspector.dock"
      data-client-attribute="data-dock"
      data-filled={to_string(@filled)}
      class="ax-inspector-dock"
    >
      <ResizeHandle.resize_handle
        :if={@filled}
        id="studio-inspector-resize"
        data-part="inspector-resize"
        target="studio-panel"
        property="--ax-inspector-w"
        edge="inline-start"
        label={gettext("Resize the inspection panel")}
        data-collapse-target="studio-inspector-dock"
        data-collapse-attribute="data-dock"
        data-collapse-value="collapsed"
        class={[
          "relative z-20 hidden w-ax-200 shrink-0 cursor-col-resize touch-none select-none",
          "-me-ax-100 bg-transparent",
          "after:absolute after:inset-y-0 after:left-1/2 after:w-px after:-translate-x-1/2",
          "after:bg-transparent after:transition-colors after:content-['']",
          "hover:after:bg-border data-[dragging]:after:bg-ring",
          "focus-visible:after:bg-ring focus-visible:outline-none",
          Tiers.at(:columns, "block")
        ]}
      />
      <%!-- `studio/FR-537/S1`: below the column tier the dock is a bottom
            sheet; its top edge resizes it and a swipe down collapses it. --%>
      <ResizeHandle.resize_handle
        :if={@filled}
        id="studio-inspector-sheet-resize"
        data-part="sheet-resize"
        target="studio-inspector-dock"
        property="--ax-dock-h"
        edge="block-start"
        orientation="horizontal"
        label={gettext("Resize the editor")}
        data-collapse-attribute="data-dock"
        data-collapse-value="collapsed"
        class={["ax-sheet-grip", Tiers.at(:columns, "hidden")]}
      />
      <div data-part="inspector-dock-body" class="flex min-h-0 min-w-0 flex-1">
        {render_slot(@inner_block)}
        <div
          data-part="inspector-placeholder"
          aria-hidden="true"
          class="flex-1 rounded-xl bg-card shadow-floating"
        />
      </div>
      <div data-part="inspector-dock-toolbar" class="ax-dock-toolbar">
        <Button.button
          id="studio-inspector-expand"
          type="button"
          variant="ghost"
          size="icon-sm"
          aria-controls="studio-inspector-dock"
          aria-label={gettext("Show the editor")}
          phx-click={
            JS.dispatch("axonn:client-state",
              to: "#studio",
              detail: %{target: "studio-inspector-dock", attribute: "data-dock", values: ["open"]}
            )
          }
        >
          <.icon name="lucide-sliders-horizontal" class="size-4" />
        </Button.button>
      </div>
    </div>
    """
  end
end
