defmodule LagrangeWeb.Shell.Header do
  @moduledoc """
  The persistent header above the workspace on every studio surface, plus the
  flash region and the connection indication (`studio/FR-035`). The header
  carries navigation only; the view tabs, the publish control and the account
  menu are the product's slots.

  `#studio-flash` carries `data-authored-by="platform"`; its only source is the
  server's `@flash`. The connection card is bound to `phx-disconnected` /
  `phx-connected`, and uses `class="hidden"` rather than the `hidden`
  attribute, which Preflight's `!important` would keep hidden.
  """
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  import LagrangeWeb.Shell.CoreComponents, only: [flash: 1]

  alias LagrangeWeb.Shell.Tiers
  alias LagrangeWeb.Shell.Type
  alias LagrangeWeb.Shell.UI.Card
  alias Phoenix.LiveView.JS

  attr :flash, :map, default: %{}, doc: "The platform's own messages for this session."

  attr :header?, :boolean,
    default: true,
    doc: """
    Whether the header bar itself is drawn.

    ⚠️ `false` does **not** turn the flash region or the connection
    indication off. They render either way, outside the `<header>`, so a
    refusal keeps its one home on an arrangement that asks for no chrome.
    """

  slot :views,
    doc: """
    The workspace's view tabs.

    ⚠️ They fit because the row holds only navigation; a crowded `flex-nowrap`
    row lays a region out 0 px wide at 375 px.
    """

  slot :publish, doc: "The publish control, at the leading edge of the account menu."

  slot :account,
    doc: """
    The account menu, at the trailing edge. Its argument is the class that
    pushes it to the end of the row when no publish control is drawn.
    """

  def header(assigns) do
    ~H"""
    <%!-- Server-rendered `flash/1`, not `UI.Toast`, which clears the flash on
          mount. `pointer-events-none` keeps the strip from eating clicks. --%>
    <div
      id="studio-flash"
      data-part="studio-flash"
      data-authored-by="platform"
      aria-live="polite"
      class="pointer-events-none fixed inset-x-0 bottom-ax-300 z-50 mx-auto flex w-full max-w-md flex-col gap-ax-100 px-ax-300"
    >
      <.flash
        id="studio-flash-info"
        kind={:info}
        flash={@flash}
        data-part="studio-flash-message"
      />
      <.flash
        id="studio-flash-error"
        kind={:error}
        flash={@flash}
        data-part="studio-flash-message"
      />
    </div>

    <div
      id="studio-shell-status"
      data-part="studio-shell-status"
      class="pointer-events-none fixed inset-x-0 top-ax-100 z-50 flex flex-col items-center gap-ax-100 px-ax-300"
    >
      <Card.card
        id="studio-connection"
        data-part="studio-connection"
        role="status"
        phx-disconnected={JS.show(to: "#studio-connection")}
        phx-connected={JS.hide(to: "#studio-connection")}
        class={"pointer-events-auto hidden shrink-0 px-ax-100 py-ax-75 #{Type.at(:body)}"}
      >
        {gettext("Not connected. Changes cannot be sent.")}
      </Card.card>
    </div>

    <%!-- The row wraps at the base tier only, so a phone never clips a
          control; from the column tier up it is a single line. No `border-b`
          and no `bg-*`: the header shares `#studio`'s washed ground with the
          rail. --%>
    <header
      :if={@header?}
      id="studio-header"
      data-part="studio-header"
      class={[
        "flex shrink-0 flex-wrap items-center gap-ax-200 px-ax-300 py-ax-100",
        Tiers.at(:columns, "flex-nowrap")
      ]}
    >
      <%!-- `studio/FR-530/S1`: moves with the floating rail; `app.css`. --%>
      <div :if={@views != []} data-part="studio-header-views" class="ax-follow-rail flex min-w-0">
        {render_slot(@views)}
      </div>

      <%!-- Only the first of the publish control and the account menu carries
            `ml-auto`: two auto margins open a gap. --%>
      <div :if={@publish != []} data-part="studio-header-publish" class="ml-auto flex shrink-0">
        {render_slot(@publish)}
      </div>

      {render_slot(@account, @publish == [] && "ml-auto")}
    </header>
    """
  end
end
