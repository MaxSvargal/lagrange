defmodule AxonnWeb.Shell.LandingArrangement do
  @moduledoc """
  The landing arrangement: the arrangement with no project open. A greeting,
  the composer in the middle and the organization's recent sessions and
  projects quiet at the foot. `#studio-empty-state` renders only when `@empty?`.
  """
  @moduledoc tier: :internal
  use Phoenix.Component
  use Gettext, backend: AxonnWeb.Gettext

  import AxonnWeb.Shell.CoreComponents, only: [icon: 1]

  alias AxonnWeb.Shell.Rail.Presenter
  alias AxonnWeb.Shell.Rhythm
  alias AxonnWeb.Shell.Tiers
  alias AxonnWeb.Shell.Type

  attr :empty?, :boolean, required: true

  attr :projects, :list,
    default: [],
    doc: "The organization's project views, the rail's; recent sessions derive from it."

  attr :logo, :map,
    default: %{},
    doc: "The mark above the greeting as `%{light:, dark:, alt:}`; empty draws none."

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

  # Rows per index list. Uncapped, the index pushes the composer off-screen;
  # the badge and rail still reach every row.
  @index_limit 6

  def landing_arrangement(assigns) do
    # Session labels and ordering: `Rail.Presenter`.
    assigns =
      assigns
      |> assign(:recent_sessions, Presenter.recent_sessions(assigns.projects, @index_limit))
      |> assign(:listed_projects, Enum.take(assigns.projects, @index_limit))

    ~H"""
    <%!-- Centred bounded brief column, composer in the middle, existing
          sessions/projects quiet at the foot. `isolate` gives the glyph field
          backdrop's negative z a stacking context. Not `justify-center`: it
          clips tall content. --%>
    <div
      id="studio-landing"
      data-part="landing-arrangement"
      class="ax-landing-wash relative isolate flex min-h-full shrink-0 flex-col"
    >
      <canvas id="studio-landing-glyphfield" phx-hook=".Glyphfield" phx-update="ignore" />
      <%!-- The first window: brief column and index, one scroller tall
            (`app.css`). --%>
      <div
        data-part="landing-first-window"
        class={["flex flex-1 shrink-0 flex-col", Rhythm.inset(:page), Rhythm.gap(:section)]}
      >
        <%!-- `my-auto` centres vertically and pins the index to the foot;
            `self-center` centres horizontally. --%>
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

        <%!-- The index: two plain lists at the foot, side by side at the column
            tier. `shrink-0` keeps it pinned; without it a squeezed layout
            takes room from it first. Breakpoints come from `Tiers`. --%>
        <div
          :if={!@empty? and @projects != []}
          id="studio-landing-index"
          data-part="landing-index"
          class={[
            "flex w-full shrink-0 flex-col",
            Tiers.at(:columns, "flex-row"),
            Rhythm.gap(:section)
          ]}
        >
          <%!-- Recent sessions, derived from `@projects` (`Rail.Presenter`). --%>
          <section
            :if={@recent_sessions != []}
            id="studio-landing-sessions"
            data-part="landing-sessions"
            class={["flex min-w-0 flex-1 flex-col", Rhythm.gap(:control)]}
            aria-labelledby="studio-landing-sessions-heading"
          >
            <h2
              id="studio-landing-sessions-heading"
              class={"#{Type.at(:detail)} ax-landing-ink-muted"}
            >
              {gettext("Recent sessions")}
            </h2>
            <ul class="flex flex-col">
              <li :for={entry <- @recent_sessions}>
                <%!-- The rail's own event; `StudioLive` resolves the project. --%>
                <button
                  type="button"
                  phx-click="select_conversation"
                  phx-value-conversation-id={entry.conversation.thread.id}
                  data-part="landing-session"
                  data-conversation-id={entry.conversation.thread.id}
                  class={[
                    "ax-transition ax-focus flex w-full min-w-0 items-center gap-ax-100 py-ax-75",
                    "text-left ax-landing-ink-muted hover:ax-landing-ink focus-visible:ax-landing-ink",
                    Type.at(:prose)
                  ]}
                >
                  <.icon name="lucide-message-square" class="size-4 shrink-0" />
                  <%!-- `flex-1` on both halves, or a long project name
                      truncates the session name at 375px. --%>
                  <span class="min-w-0 flex-1 truncate">{Presenter.session_label(entry.conversation)}</span>
                  <span class="min-w-0 flex-1 truncate text-right">{entry.project.name}</span>
                </button>
              </li>
            </ul>
          </section>

          <%!-- Projects, capped at `@index_limit`; same `select_project` event as the rail. --%>
          <section
            id="studio-landing-projects"
            data-part="landing-projects"
            class={["flex min-w-0 flex-1 flex-col", Rhythm.gap(:control)]}
            aria-labelledby="studio-landing-projects-heading"
          >
            <h2
              id="studio-landing-projects-heading"
              class={"#{Type.at(:detail)} ax-landing-ink-muted"}
            >
              {gettext("Projects")}
            </h2>
            <ul class="flex flex-col">
              <li :for={view <- @listed_projects}>
                <button
                  type="button"
                  phx-click="select_project"
                  phx-value-project-id={view.project.id}
                  data-part="landing-project"
                  data-project-id={view.project.id}
                  class={[
                    "ax-transition ax-focus flex w-full min-w-0 items-center gap-ax-100 py-ax-75",
                    "text-left ax-landing-ink-muted hover:ax-landing-ink focus-visible:ax-landing-ink",
                    Type.at(:prose)
                  ]}
                >
                  <.icon name="lucide-folder" class="size-4 shrink-0" />
                  <span class="min-w-0 flex-1 truncate">{view.project.name}</span>
                  <span class="shrink-0">{Presenter.session_count_label(view.conversations)}</span>
                </button>
              </li>
            </ul>
          </section>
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
    <img :if={@logo[:light]} src={@logo.light} alt={@logo.alt} class="mb-ax-300 w-20 dark:hidden" />
    <img
      :if={@logo[:dark]}
      src={@logo.dark}
      alt={@logo.alt}
      class="mb-ax-300 hidden w-20 dark:block"
    />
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
