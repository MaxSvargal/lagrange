defmodule LagrangeWeb.Shell.Chat do
  @moduledoc """
  The selected conversation's working surface in the rail, beneath the session
  list: the pinned plan, the transcript with its waiting line, the host
  requests and the composer dock. `data-part="selected-conversation"` and its
  `data-conversation-id` say which conversation is on screen.
  """
  @moduledoc tier: :extension
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  import LagrangeWeb.Shell.CoreComponents, only: [icon: 1]

  alias LagrangeWeb.Shell.Suggestions
  alias LagrangeWeb.Shell.Transcript
  alias LagrangeWeb.Shell.Type
  alias LagrangeWeb.Shell.UI.Button
  alias LagrangeWeb.Shell.UI.ScrollArea
  alias LagrangeWeb.Shell.UI.Separator
  alias LagrangeWeb.Shell.UI.Skeleton
  alias LagrangeWeb.Shell.Waiting

  attr(:selected_conversation_id, :string, default: nil)
  attr(:lanes, :list, default: [], doc: "The lanes the transcript draws its turns in.")

  attr(:run_activity, :atom,
    default: :ended,
    doc: """
    What the run on screen is doing: `LagrangeWeb.Shell.Live.Activity`'s
    `:working`, `:awaiting_decision` or `:ended`. The waiting line runs only
    while it is `:working`.
    """
  )

  attr(:sending?, :boolean,
    default: false,
    doc: "Whether a sentence this tab sent is still being read."
  )

  attr(:revising?, :boolean,
    default: false,
    doc: "Whether a design revision of this conversation is still streaming."
  )

  attr(:run_paused?, :boolean,
    default: false,
    doc: """
    Whether the run on screen is parked on a `:paused` gate. A third state
    beside `run_activity`, derived from the run's own open gate so it survives
    a reload.
    """
  )

  attr(:forked_from, :map,
    default: nil,
    doc: "The conversation this one was forked from, `%{id:, title:}`, or `nil`."
  )

  attr(:transcript_turns, :any,
    required: true,
    doc: "The selected conversation's latest run, in turns, as a stream."
  )

  attr(:transcript_empty?, :boolean,
    default: false,
    doc: "Whether that feed has nothing in it. A stream cannot be asked."
  )

  attr(:transcript_reading?, :boolean,
    default: false,
    doc: """
    Whether `TranscriptPane` is still reading the conversation
    (`@transcript_reading != nil`). The transcript is drawn `aria-busy`
    until the read lands.
    """
  )

  attr(:transcript_earlier?, :boolean,
    default: false,
    doc: "Whether earlier runs' replies are still unread (`agents/FR-431/S5`)."
  )

  attr(:transcript_template, :map, default: nil, doc: "`studio/FR-237/S1`, for the transcript.")

  attr(:transcript_waiting, :list,
    default: nil,
    doc: """
    the stage in flight's own waiting lines, or `nil` when no
    stage has offered any. `nil` is the generic state and not an absence.
    """
  )

  attr(:build_progress, :map,
    default: nil,
    doc: "how far the application's build has come, drawn on the waiting line."
  )

  attr(:suggestions, :list,
    default: [],
    doc: "the row of suggestions above the composer, or `[]`."
  )

  slot(:banner, doc: "A banner above the plan, such as the template being edited.")

  slot(:plan,
    doc: """
    The run's plan, pinned above the transcript and outside its scroller, with
    a separator under it. Fill it only when there is a plan to draw.
    """
  )

  slot(:gate, doc: "The open gate the conversation answers, inside the scroller.")
  slot(:briefing, doc: "The open briefing gate's form, inside the scroller after the transcript.")
  slot(:offers, doc: "Offers beside the input, after the suggestions.")
  slot(:composer, doc: "The docked composer.")

  def chat(assigns) do
    ~H"""
    <section id="studio-chat" data-part="chat" class="flex min-h-0 flex-1 flex-col">
      <div
        :if={@selected_conversation_id}
        data-part="selected-conversation"
        data-conversation-id={@selected_conversation_id}
        class="flex min-h-0 flex-1 flex-col"
      >
        <button
          :if={@forked_from}
          type="button"
          id="studio-forked-from"
          phx-value-conversation-id={@forked_from.id}
          {LiveOptimistic.pick("select_conversation", "rail-conversation", @forked_from.id,
            attribute: "data-selected"
          )}
          data-part="forked-from"
          data-forked-from={@forked_from.id}
          class={"#{Type.at(:annotation)} ax-focus ax-transition flex w-full min-w-0 items-center gap-ax-50 px-ax-100 py-ax-75 text-left text-muted-foreground ax-wash-hover hover:text-foreground"}
        >
          <.icon name="lucide-git-branch" class="size-3.5 shrink-0" />
          <span class="truncate">{gettext("Fork of %{title}", title: @forked_from.title)}</span>
        </button>
        {render_slot(@banner)}
        {render_slot(@plan)}
        <Separator.separator :if={@plan != []} />
        <div data-part="transcript-region" class="relative flex min-h-0 flex-1 flex-col">
          <div
            id="studio-transcript-skeleton"
            aria-hidden="true"
            data-part="transcript-skeleton"
            data-optimistic-stand-in="skeleton"
            class="pointer-events-none absolute inset-0 flex flex-col gap-ax-300 p-ax-100 opacity-0"
          >
            <Skeleton.skeleton class="h-4 w-3/4" />
            <Skeleton.skeleton class="h-4 w-full" />
            <Skeleton.skeleton class="h-4 w-2/3" />
          </div>
          <div
            id="studio-transcript-copy"
            inert
            aria-hidden="true"
            phx-update="ignore"
            phx-hook=".TranscriptCopy"
            data-part="transcript-copy"
            data-optimistic-stand-in="copy"
            class="pointer-events-none absolute inset-0 overflow-hidden p-ax-100 opacity-0"
          >
          </div>
          <ScrollArea.scroll_area
            id="studio-transcript-scroll"
            data-part="transcript-scroll"
            data-transcript-of={@selected_conversation_id}
            phx-hook=".TranscriptScroll"
            class="min-h-0 flex-1"
          >
            <div class="p-ax-100">
              <button
                :if={@transcript_earlier?}
                type="button"
                phx-click="load_earlier_runs"
                data-part="transcript-earlier"
                class={"#{Type.at(:prose)} ax-focus mb-ax-200 w-full rounded-md p-ax-100 text-muted-foreground ax-wash-hover"}
              >
                {gettext("Show earlier replies")}
              </button>
              <Transcript.transcript
                turns={@transcript_turns}
                lanes={@lanes}
                empty?={@transcript_empty?}
                reading?={@transcript_reading?}
                template={@transcript_template}
              />
              <Waiting.waiting
                lines={@transcript_waiting}
                running?={@run_activity == :working or @sending? or @revising?}
                build={@build_progress}
              />
              <div
                :if={@run_paused?}
                data-part="paused"
                role="status"
                class={"mt-ax-100 rounded-md border border-border bg-muted/40 px-ax-125 py-ax-100 #{Type.at(:prose)} text-muted-foreground"}
              >
                {gettext("Paused. Resume it, or send a message and this build carries on from here.")}
              </div>
              {render_slot(@gate)}
              {render_slot(@briefing)}
            </div>
          </ScrollArea.scroll_area>
          <div
            data-part="transcript-jump-region"
            class="pointer-events-none absolute inset-x-0 bottom-ax-100 flex justify-center"
          >
            <Button.button
              type="button"
              id="studio-transcript-jump"
              data-part="transcript-jump"
              variant="secondary"
              size="icon-sm"
              hidden
              aria-label={gettext("Jump to latest")}
              class="ax-transcript-jump pointer-events-auto shadow-floating"
            >
              <.icon name="lucide-arrow-down" class="size-4" />
            </Button.button>
          </div>
        </div>
        <script :type={Phoenix.LiveView.ColocatedHook} name=".TranscriptCopy">
          import hook from "@/js/studio/chat/transcript_copy";
          export default hook;
        </script>
        <script :type={Phoenix.LiveView.ColocatedHook} name=".TranscriptScroll">
          import hook from "@/js/studio/chat/transcript_scroll.js";
          export default hook;
        </script>
      </div>
      <p
        :if={!@selected_conversation_id && @composer == []}
        class={"p-ax-100 #{Type.at(:prose)} text-muted-foreground"}
      >
        {gettext("No conversation selected.")}
      </p>
      <%!-- With no conversation the dock starts a new one in the open
            project. --%>
      <div :if={!@selected_conversation_id && @composer != []} class="flex-1" />
      <div
        :if={@selected_conversation_id || @composer != []}
        data-part="composer-dock"
        class="shrink-0 p-ax-100"
      >
        <Suggestions.suggestions entries={@suggestions} />
        {render_slot(@offers)}
        {render_slot(@composer)}
      </div>
    </section>
    """
  end

  @doc "the region `chat/1` fills, drawn loading in the first response."
  def frame(assigns) do
    ~H"""
    <section
      id="studio-chat"
      data-part="chat"
      aria-busy="true"
      class="flex min-h-0 flex-1 flex-col"
    >
    </section>
    """
  end
end
