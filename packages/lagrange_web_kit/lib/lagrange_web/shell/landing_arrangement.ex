defmodule LagrangeWeb.Shell.LandingArrangement do
  @moduledoc """
  The landing arrangement: the arrangement with no project open. A greeting
  and the composer in the middle (`studio/FR-550`: no index; the rail lists
  projects and sessions). `#studio-empty-state` renders only when `@empty?`.
  """
  @moduledoc tier: :extension
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  alias LagrangeWeb.Shell.Rhythm
  alias LagrangeWeb.Shell.Type

  attr :empty?, :boolean, required: true

  attr :logo, :map,
    default: %{},
    doc:
      "The mark above the greeting as `%{light:, dark:, alt:, href:}`; `href` links it, empty draws none."

  attr :greeting, :any,
    default: nil,
    doc:
      "Heading as `{text, tone}`, the tone written to `data-tone`. `nil` is the default question, read at render so it is in the reader's language."

  slot :composer, doc: "The brief composer, drawn when no panel replaces it."

  slot :panel,
    doc: """
    `studio/FR-206`, `studio/FR-215`. Replaces the composer when the surface asks
    something else.

    ⚠️ Must stay a slot at the composer's tree position with its id:
    `studio/FR-215/S1` grades that morphdom keeps ONE node across states.
    """

  def landing_arrangement(assigns) do
    ~H"""
    <%!-- Centred bounded brief column, composer in the middle. `isolate` gives the glyph field
          backdrop's negative z a stacking context. Not `justify-center`: it
          clips tall content. --%>
    <div
      id="studio-landing"
      data-part="landing-arrangement"
      class="ax-landing-wash relative isolate flex min-h-full shrink-0 flex-col"
    >
      <canvas id="studio-landing-glyphfield" phx-hook=".Glyphfield" phx-update="ignore" />
      <%!-- The first window: the brief column, one scroller tall (`app.css`). --%>
      <div
        data-part="landing-first-window"
        class={["flex flex-1 shrink-0 flex-col", Rhythm.inset(:page), Rhythm.gap(:section)]}
      >
        <%!-- `my-auto` centres vertically; `self-center` horizontally. --%>
        <div class={["my-auto flex w-full max-w-2xl flex-col self-center", Rhythm.gap(:section)]}>
          <%!-- `<h1>` because the message is the view here. --%>
          <div
            :if={@empty?}
            id="studio-empty-state"
            data-part="empty-state"
            class={["flex flex-col items-center text-center", Rhythm.gap(:control)]}
          >
            <.greeting greeting={@greeting} logo={@logo} />
          </div>

          <div
            :if={!@empty?}
            id="studio-landing-prompt"
            data-part="landing-prompt"
            class={["flex flex-col items-center text-center", Rhythm.gap(:control)]}
          >
            <.greeting greeting={@greeting} logo={@logo} />
          </div>

          <%!-- Submit creates project and conversation without navigating.
              Keep it identical to the docked form. --%>
          {render_slot(@panel)}
          {if @panel == [], do: render_slot(@composer)}
        </div>
      </div>
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".Glyphfield">
      import hook from "@/js/studio/landing/glyphfield.js";
      export default hook;
    </script>
    """
  end

  attr :greeting, :any, required: true
  attr :logo, :map, required: true

  # `w-full` keeps the view-transition snapshots the same box, so new words
  # fade instead of stretching.
  defp greeting(%{greeting: nil} = assigns),
    do: greeting(%{assigns | greeting: {gettext("What's on your mind?"), :loud}})

  defp greeting(assigns) do
    ~H"""
    <.dynamic_tag
      :if={@logo != %{}}
      tag_name={if @logo[:href], do: "a", else: "div"}
      data-part="landing-logo"
      {if @logo[:href], do: [href: @logo.href], else: []}
      class="ax-focus mb-ax-300 w-20 rounded-md"
    >
      <img :if={@logo[:light]} src={@logo.light} alt={@logo.alt} class="w-full dark:hidden" />
      <img :if={@logo[:dark]} src={@logo.dark} alt={@logo.alt} class="hidden w-full dark:block" />
    </.dynamic_tag>
    <h1
      data-part="landing-greeting"
      data-tone={elem(@greeting, 1)}
      class={[
        Type.at(:display),
        "mb-ax-300 w-full ax-landing-ink"
      ]}
    >
      {elem(@greeting, 0)}
    </h1>
    """
  end
end
