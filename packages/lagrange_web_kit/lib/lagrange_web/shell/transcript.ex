defmodule LagrangeWeb.Shell.Transcript do
  @moduledoc """
  The selected conversation's run events, drawn as authored turns.

  Prose, tool activity and platform progress rows share one feed in arrival
  order. Prose renders expanded; tool activity is one row per call.

  Model text cannot present itself as a platform message: `data-authored-by`
  comes from the event's `kind`, never the payload, and HEEx escapes payload
  text. Call outcomes go through `LagrangeWeb.Shell.State`.

  The fold lives in `Transcript.Presenter`; the subscription and stream in
  `LagrangeWeb.Shell.Live.TranscriptPane`. The stream unit is the turn, not the
  row, so attribution survives.
  """
  @moduledoc tier: :internal
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  import LagrangeWeb.Shell.CoreComponents, only: [icon: 1]
  import LagrangeWeb.Shell.UI.ActionButton, only: [action_button: 1]

  alias LagrangeWeb.Shell.MessageAttachments
  alias LagrangeWeb.Shell.Panes
  alias LagrangeWeb.Shell.PartialJson
  alias LagrangeWeb.Shell.PartialMarkdown
  alias LagrangeWeb.Shell.State
  alias LagrangeWeb.Shell.Transcript.Presenter
  alias LagrangeWeb.Shell.Type
  alias LagrangeWeb.Shell.Wording
  alias LagrangeWeb.Shell.WordSpans
  alias LagrangeWeb.Shell.UI.Collapsible

  # The `code_editor` esbuild bundle as a URL, not an import, so CodeMirror
  # stays out of `app.js` and loads only when a call is opened. Through `~p`
  # so the URL is digested, through the endpoint `config :lagrange_web_kit,
  # LagrangeWeb.Shell` names.
  defp editor_bundle do
    case Lagrange.Config.get_env(:lagrange_web_kit, LagrangeWeb.Shell, [])[:endpoint] do
      nil -> "/assets/js/code-editor.js"
      endpoint -> Phoenix.VerifiedRoutes.static_path(endpoint, "/assets/js/code-editor.js")
    end
  end

  attr(:id, :string, required: true)
  attr(:turn, :map, required: true)
  attr(:lanes, :list, default: [])
  slot(:inner_block, required: true)

  defp turn(assigns) do
    ~H"""
    <%!-- The person's turn is an inset bubble, the agent's full width. The
          `sr-only` caption carries attribution for screen readers. --%>
    <li
      id={@id}
      data-part="transcript-turn"
      data-authored-by={@turn.author}
      data-source-turn={@turn[:source?]}
      class={
        [
          "ax-arrive flex flex-col gap-ax-100",
          # Logical properties, so an RTL locale mirrors the turn.
          @turn.author == "person" && "items-end ps-ax-700"
        ]
      }
    >
      <span data-part="transcript-turn-author" class="sr-only">{@turn.label}</span>
      <%!-- The role that produced this stretch (`Lagrange.Engine.Role.label/1`),
            drawn only where it changes. Beside the `sr-only` author, not
            instead of it. --%>
      <span
        :if={@turn.role_label}
        data-part="transcript-turn-role"
        data-role={@turn.role}
        data-tone={tone(@turn[:designer], @lanes)}
        class={"text-foreground #{Type.at(:annotation)}"}
      >
        {@turn.role_label}
      </span>
      {render_slot(@inner_block)}
    </li>
    """
  end

  attr(:turns, :list, required: true, doc: "`{dom_id, turn}`, each turn with its `rows`.")
  attr(:lanes, :list, default: [])
  attr(:panes, :any, default: nil)

  @doc """
  Turns drawn with no `LiveComponent`, so they can become a
  string off the LiveView's process.
  """
  def turns_at_rest(assigns) do
    ~H"""
    <ol data-part="transcript-turns" class="flex flex-col gap-ax-300">
      <.turn :for={{dom_id, turn} <- @turns} id={dom_id} turn={turn} lanes={@lanes}>
        <ol data-part="transcript-turn-body" class="flex min-w-0 max-w-full flex-col gap-ax-200">
          <.row_item :for={row <- turn.rows} row={row} panes={@panes} />
        </ol>
      </.turn>
    </ol>
    """
  end

  attr(:row, :map, required: true)
  attr(:panes, :any, default: nil)

  @doc "One row's `<li>`, the transcript's DOM contract (`LagrangeWeb.Shell.TranscriptRow`)."
  def row_item(assigns) do
    ~H"""
    <li
      id={Presenter.row_dom_id(@row)}
      data-part={Presenter.row_part(@row)}
      data-kind={@row.kind}
      data-seq={@row.seq}
      data-authored-by={Presenter.authored_by(@row.kind)}
      class={Type.at(:prose)}
    >
      {transcript_row(%{event: @row, panes: @panes, __changed__: nil})}
    </li>
    """
  end

  attr(:turns, :any,
    required: true,
    doc: "`@streams.transcript_turns`, or any enumerable of `{dom_id, turn}`."
  )

  attr(:empty?, :boolean,
    default: false,
    doc: "`socket.assigns.transcript_empty?`. A stream cannot be asked."
  )

  attr(:reading?, :boolean,
    default: false,
    doc: "Whether the conversation is still being read, drawn as `aria-busy`."
  )

  attr(:lanes, :list,
    default: [],
    doc: "The product's lane names, in order, each paired with one of the shell's six tones."
  )

  attr(:panes, :any,
    default: nil,
    doc: "The product's `LagrangeWeb.Shell.Panes` registry, for rows a pane draws."
  )

  attr(:template, :map,
    default: nil,
    doc: """
    the gallery template the conversation started from,
    `%{slug:, digest:, title:}`, or
    `nil`. Drawn above the first message.
    """
  )

  @doc """
  The selected conversation's run, drawn.

  An empty conversation says so: a blank region looks like a broken
  subscription.
  """
  def transcript(assigns) do
    ~H"""
    <%!-- The column's own scroller (`#studio-transcript-scroll`) owns the
          scrolling; the transcript is what it scrolls. --%>
    <section
      id="studio-transcript"
      data-part="transcript"
      aria-busy={@reading? && "true"}
      data-quote-source="chat"
      phx-hook=".QuoteSource"
    >
      <div
        :if={@template}
        data-part="transcript-template"
        class="mb-ax-200 flex items-center gap-ax-200 rounded-md border border-border p-ax-100"
      >
        <img
          src={"/gallery/previews/#{@template.slug}/#{@template.digest}/poster.webp"}
          alt=""
          class="aspect-4/3 w-16 shrink-0 rounded-sm object-cover"
        />
        <span class={"#{Type.at(:prose)} min-w-0"}>
          <span class="block text-muted-foreground">{gettext("Started from the template")}</span>
          <span class="block truncate">{@template.title}</span>
        </span>
      </div>
      <p
        :if={@empty? and is_nil(@template)}
        data-part="transcript-empty"
        class={"#{Type.at(:prose)} text-muted-foreground"}
      >
        {gettext("Nothing from the agent yet.")}
      </p>
      <%!-- Turns, not rows: attribution is said once per run of rows, grouped
            by `Presenter.authored_by/1` from the event's kind. Rendered
            unconditionally: removing a stream container loses its contents. --%>
      <ol
        id="studio-transcript-turns"
        phx-update="stream"
        data-part="transcript-turns"
        class="flex flex-col gap-ax-300"
      >
        <.turn :for={{dom_id, turn} <- @turns} id={dom_id} turn={turn} lanes={@lanes}>
          <%!-- A streamed turn carries a `body` the pane's own component draws,
                so an event re-sends only changed rows. The module comes with
                the item, so this layer names no pane module. --%>
          <.live_component
            :if={turn[:body]}
            module={turn.body.module}
            id={dom_id <> "-body"}
            body={turn.body}
          />
          <ol
            :if={!turn[:body]}
            data-part="transcript-turn-body"
            class="flex min-w-0 max-w-full flex-col gap-ax-200"
          >
            <%!-- One `LiveComponent` per row. `module={...}` is a runtime
                  reference, avoiding a compile cycle with `TranscriptRow`. --%>
            <.live_component
              :for={row <- turn.rows}
              module={LagrangeWeb.Shell.TranscriptRow}
              id={Presenter.row_dom_id(row)}
              row={row}
              panes={@panes}
            />
          </ol>
        </.turn>
      </ol>
      <div
        id="studio-held-send"
        phx-update="ignore"
        hidden
        data-part="held-send"
        class="ax-bubble ms-auto mt-ax-300 w-fit bg-card px-ax-300 py-ax-200 shadow-surface-xs text-chat whitespace-pre-wrap break-words text-foreground-secondary"
      >
      </div>
    </section>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".QuoteSource">
      import hook from "@/js/studio/transcript/quote_source.js";
      export default hook;
    </script>
    """
  end

  # One row, dispatched on `kind`. Called as a plain function, never as
  # component syntax, which would add a compile cycle with `TranscriptRow`.
  attr(:event, :map, required: true, doc: "One row of `Presenter.folded/1`.")
  attr(:panes, :any, default: nil, doc: "The product's pane registry, or `nil`.")

  @doc false
  # Labels come from the kind, never the payload, so a model cannot name
  # itself as the platform.
  def transcript_row(%{event: %{kind: :model_output}} = assigns) do
    assigns = assign(assigns, :view, prose_view(assigns.event.payload, Map.get(assigns, :panes)))

    # Payload keys may be strings or atoms; `Presenter.field/2` reads both.
    case Presenter.field(assigns.event.payload, "parent_tool_use_id") do
      parent when is_binary(parent) and parent != "" ->
        assigns
        |> assign(:parent, parent)
        |> assign(:role, Presenter.field(assigns.event.payload, "role"))
        |> sub_agent_turn()

      _own_words ->
        role_prose(assigns)
    end
  end

  # One row per call with its name, input and outcome. `status` is read, not
  # inferred from `result`: an empty result can be a success or a failure.
  # A narrating call draws as prose; one with no text falls through to a tool
  # row so it stays visible.
  def transcript_row(%{event: %{kind: :tool_call}} = assigns) do
    payload = assigns.event.payload

    with true <- Wording.narration?(Presenter.field(payload, "name")),
         said when is_binary(said) <- Wording.narration_text(Presenter.field(payload, "input")) do
      assigns |> assign(:said, said) |> narration_prose()
    else
      _not_speech -> assigns |> assign(:grouped, false) |> tool_call_row()
    end
  end

  # A send with a mention: one bubble, as typed, each line
  # saying where it went and what became of it there. `data-addressee` is the
  # chip's encoding and `data-fate` the row's, so a reader compares the
  # records and not the translated words. `data-explicit` when the person
  # named an addressee in it.
  def transcript_row(%{event: %{kind: :person_prompt, payload: %{"lines" => lines}}} = assigns)
      when is_list(lines) do
    assigns =
      assigns
      |> assign(:lines, lines)
      |> assign(:attachments, Presenter.field(assigns.event.payload, "attachments") || [])

    ~H"""
    <div
      data-part="person-message"
      data-explicit={@event.payload["explicit"] && "true"}
      class="flex flex-col items-end gap-ax-25"
    >
      <div
        data-part="person-prompt"
        class="ax-bubble flex w-fit flex-col gap-ax-50 bg-card px-ax-300 py-ax-200 shadow-surface-xs text-chat text-foreground-secondary"
      >
        <div :for={line <- @lines} data-part="message-line" class="flex flex-col">
          <span class="whitespace-pre-wrap break-words" phx-no-format>{line["text"]}</span>
          <span class="flex flex-wrap gap-ax-100">
            <span
              :for={to <- line["addressees"]}
              data-part="line-addressee"
              data-addressee={to["addressee"]}
              data-fate={to["fate"]}
              class={"#{Type.at(:annotation)} text-muted-foreground data-[fate=handed_back]:line-through"}
            >
              {gettext("to %{addressee}", addressee: to["words"])}
            </span>
          </span>
        </div>
      </div>
      <MessageAttachments.list attachments={@attachments} />
    </div>
    """
  end

  # The person's own turn, drawn as typed, with no markdown pass.
  def transcript_row(%{event: %{kind: :person_prompt}} = assigns) do
    assigns =
      assigns
      |> assign(:message, Presenter.field(assigns.event.payload, "message") || %{})
      |> assign(:fork_run, Presenter.field(assigns.event.payload, "fork_run"))

    assigns =
      assign(
        assigns,
        :attachments,
        Presenter.field(assigns.event.payload, "attachments") || assigns.message[:attachments] ||
          []
      )

    ~H"""
    <%!-- `bg-card` keeps the bubble's edge against the shell. `phx-no-format`
          stops pre-wrap rendering the formatter's indentation. --%>
    <div
      data-part="person-message"
      data-fate={@message[:fate]}
      data-explicit={@message[:explicit?] && "true"}
      class="group/prompt flex flex-col items-end gap-ax-25"
    >
      <div
        data-part="person-prompt"
        class="ax-bubble w-fit bg-card px-ax-300 py-ax-200 shadow-surface-xs text-chat whitespace-pre-wrap break-words text-foreground-secondary"
        phx-no-format
      >{Presenter.field(@event.payload, "text")}</div>
      <MessageAttachments.list attachments={@attachments} />
      <%!-- Where the sentence went, in the chip's words. --%>
      <p
        :if={@message[:addressee]}
        data-part="message-addressee"
        class={"#{Type.at(:annotation)} text-muted-foreground"}
      >
        {if @message[:explicit?],
          do: gettext("You sent this to %{addressee}", addressee: @message[:addressee]),
          else: gettext("Sent to %{addressee}", addressee: @message[:addressee])}
      </p>
      <button
        :if={@fork_run}
        type="button"
        phx-click="fork_conversation"
        phx-value-run-id={@fork_run}
        data-fork-run={@fork_run}
        class={"#{Type.at(:annotation)} ax-focus ax-transition inline-flex items-center gap-ax-50 rounded-sm px-ax-50 text-muted-foreground opacity-0 ax-wash-hover hover:text-foreground focus-visible:opacity-100 group-hover/prompt:opacity-100"}
      >
        <.icon name="lucide-git-branch" class="size-3.5" />
        {gettext("Fork from here")}
      </button>
    </div>
    """
  end

  # A sentence the platform said, as plain text (never `markdown/1`), on a
  # raised surface with no rule: who said it, what was said, what can be done.
  def transcript_row(%{event: %{kind: :platform_note}} = assigns) do
    assigns = assign(assigns, :tone, Presenter.field(assigns.event.payload, "tone"))

    ~H"""
    <div
      data-part="platform-note"
      data-tone={@tone}
      class="ax-arrive flex w-fit max-w-full flex-col gap-ax-75 rounded-panel bg-card px-ax-300 py-ax-200 shadow-surface-xs"
    >
      <span
        data-part="platform-note-author"
        class={"flex items-center gap-ax-75 #{Type.at(:annotation)} font-medium text-muted-foreground"}
      >
        <.icon
          name={if @tone == "refusal", do: "lucide-circle-alert", else: "lucide-info"}
          class={["size-3.5 shrink-0", @tone == "refusal" && "text-destructive"]}
        />
        {Lagrange.Platform.Config.product_name()}
      </span>
      <p
        data-part="platform-note-text"
        class={"min-w-0 break-words #{Type.at(:prose)} text-foreground"}
      >
        <.note_target
          :if={Presenter.field(@event.payload, "target")}
          target={Presenter.field(@event.payload, "target")}
          text={Presenter.field(@event.payload, "text")}
        />
        {if is_nil(Presenter.field(@event.payload, "target")),
          do: Presenter.field(@event.payload, "text")}
        <%!-- The href is a search provider's answer: `rel` guards
              `window.opener`; the scheme is allowlisted upstream. --%>
        <a
          :if={Presenter.field(@event.payload, "link")}
          data-part="platform-note-link"
          href={Presenter.field(@event.payload, "link")}
          target="_blank"
          rel="noopener noreferrer"
          class="break-all underline underline-offset-2 hover:no-underline"
        >
          {Presenter.field(@event.payload, "link")}
        </a>
      </p>
      <div
        :if={(Presenter.field(@event.payload, "actions") || []) != []}
        data-part="platform-note-actions"
        class="flex flex-wrap gap-ax-100 pt-ax-50"
      >
        <.action_button
          :for={action <- Presenter.field(@event.payload, "actions")}
          id={"studio-transcript-#{@event.run_id}-#{@event.seq}-#{action["part"]}#{action["key"] && "-" <> action["key"]}"}
          type="button"
          size="sm"
          emphasis="filled"
          data-part={action["part"]}
          data-addressee={action["addressee"]}
          phx-click={action["event"]}
          phx-value-id={action["id"]}
          phx-value-addressee={action["addressee"]}
        >
          {action["label"]}
        </.action_button>
      </div>
    </div>
    """
  end

  # No `:plan` clause: `Presenter.rows/1` drops the row and
  # `LagrangeWeb.Shell.Plan` draws the plan above the feed. The event
  # itself must survive for `Presenter.waiting_lines/1`.

  # The folded lifecycle: one line, from `Wording.run_sentence/2`, with no
  # disclosure.
  def transcript_row(%{event: %{kind: :progress_group, events: events}} = assigns) do
    assigns =
      assign(
        assigns,
        :latest,
        Wording.run_sentence(List.last(events).kind, List.last(events).payload, assigns[:panes])
      )
      |> assign(:notice, Panes.notice(assigns[:panes], List.last(events)))

    ~H"""
    {@notice}
    <p
      :if={!@notice}
      data-part="transcript-progress"
      class={"min-w-0 break-words #{Type.at(:annotation)} text-muted-foreground"}
    >
      {@latest}
    </p>
    """
  end

  # A group of calls, open while they run and closed once settled. The header
  # says the count only; each call keeps its own disclosure.
  def transcript_row(%{event: %{kind: :tool_group, events: events}} = assigns) do
    assigns =
      assigns
      |> assign(:summary, Wording.tool_group_sentence(length(events)))

    ~H"""
    <div
      id={"studio-transcript-tools-#{@event.run_id}-#{@event.seq}-fold-wrapper"}
      data-part="tool-group"
      data-count={length(@event.events)}
      class="flex min-w-0 flex-col gap-ax-75"
    >
      <Collapsible.collapsible
        id={"studio-transcript-tools-#{@event.run_id}-#{@event.seq}-fold"}
        class="ax-arrive group/tools block min-w-0"
        data-collapsible="tool-group"
        phx-hook=".ToolGroupFold"
        open
      >
        <Collapsible.collapsible_trigger
          id={"studio-transcript-tools-#{@event.run_id}-#{@event.seq}-fold-trigger"}
          class={"ax-focus flex w-fit items-center gap-ax-50 rounded-sm text-muted-foreground #{Type.at(:prose)}"}
        >
          <span data-part="tool-group-summary">{@summary}</span>
          <.icon
            name="lucide-chevron-down"
            class="ax-transition size-3.5 shrink-0 group-data-[state=open]/tools:rotate-180"
          />
        </Collapsible.collapsible_trigger>
        <Collapsible.collapsible_content
          id={"studio-transcript-tools-#{@event.run_id}-#{@event.seq}-fold-content"}
          class="pt-ax-75 pb-ax-100"
        >
          <%!-- One card, hairlines between rows. `pb-ax-100` keeps the shadow
                clear of the clip. --%>
          <ol
            data-part="tool-group-body"
            class="flex min-w-0 flex-col divide-y divide-border overflow-hidden rounded-card bg-card shadow-card-sm"
          >
            <li
              :for={call <- @event.events}
              id={"studio-transcript-event-#{call.run_id}-#{call.seq}"}
              data-part="transcript-event"
              data-kind={call.kind}
              data-seq={call.seq}
              data-authored-by={Presenter.authored_by(call.kind)}
              class="min-w-0"
            >
              <.tool_call_row event={call} grouped />
            </li>
          </ol>
        </Collapsible.collapsible_content>
      </Collapsible.collapsible>
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".ToolGroupFold">
      import hook from "@/js/studio/transcript/tool_group_fold.js";
      export default hook;
    </script>
    """
  end

  # Everything else the run emits: platform narration, one sentence, no
  # key/value detail list.
  def transcript_row(assigns) do
    assigns =
      assigns
      |> assign(:cause, Presenter.cause(assigns.event))
      |> assign_new(:panes, fn -> nil end)

    assigns = assign(assigns, :notice, Panes.notice(assigns.panes, assigns.event))

    ~H"""
    {@notice}
    <p
      :if={!@notice}
      data-part="transcript-progress"
      class={"min-w-0 break-words #{Type.at(:annotation)} text-muted-foreground"}
    >
      {progress_label(@event, @panes)}<span
        :if={@cause}
        data-part="transcript-progress-cause"
      >{": " <> @cause}</span>
    </p>
    """
  end

  attr(:target, :string, required: true, doc: "`canvas`, or the id of the element to scroll to.")
  attr(:text, :string, required: true)

  defp note_target(%{target: "canvas"} = assigns) do
    ~H"""
    <button
      type="button"
      data-part="platform-note-target"
      data-target="canvas"
      phx-click="select_view"
      phx-value-value="canvas"
      class="ax-focus rounded-sm text-left underline underline-offset-2 hover:no-underline"
    >
      {@text}
    </button>
    """
  end

  defp note_target(assigns) do
    ~H"""
    <a
      data-part="platform-note-target"
      data-target={@target}
      href={"#" <> @target}
      class="underline underline-offset-2 hover:no-underline"
    >
      {@text}
    </a>
    """
  end

  attr(:event, :map, required: true, doc: "The `:tool_call` row being drawn.")

  attr(:grouped, :boolean, default: false, doc: "Inside a tool group, whose body is the card.")

  defp tool_call_row(assigns) do
    status = Presenter.field(assigns.event.payload, "status")
    call_id = Presenter.tool_dom_id(assigns.event)

    assigns =
      assigns
      |> assign(:status, status)
      |> assign(:status_view, State.view(:tool_call, status))
      |> assign(:sentence, tool_sentence(assigns.event.payload))

    name = Presenter.field(assigns.event.payload, "name")
    input = Presenter.field(assigns.event.payload, "input")
    root = Presenter.field(assigns.event.payload, "root")
    path = Wording.tool_file(name, input)

    {lead, named, tail} = sentence_parts(assigns.sentence, Wording.tool_subject(name, input))

    assigns =
      assigns
      |> assign(:lead, Wording.relative(lead, root))
      |> assign(:named, named)
      |> assign(:file_path, path)
      |> assign(:project_path, path && Wording.project_path(path, root))
      # `named` is nil when the sentence omits the file; `path` is not.
      |> assign(:path, path && ((root && Wording.display_path(path, root)) || path))
      |> assign(:shown, named)
      |> assign(:whole, named && path && ((root && Wording.display_path(path, root)) || path))
      |> assign(:tail, Wording.relative(tail, root))
      |> assign(:openable?, Map.get(assigns.event, :file) != nil)
      |> assign(:command, Wording.tool_command(name, input, root))
      |> assign(:result, result(Presenter.field(assigns.event.payload, "result"), root))
      |> assign(:shell?, is_binary(name) and String.downcase(name) == "bash")
      |> assign(:editor_bundle, editor_bundle())
      |> assign(:call_id, call_id)

    ~H"""
    <%!-- Each call is its own `Collapsible` root, closed by default. The
          wrapper sits outside the root: a `<summary>` must be the
          `<details>`' direct child. --%>
    <div
      id={@call_id <> "-wrapper"}
      data-part="tool-call"
      data-status={@status}
      data-tool-name={Presenter.field(@event.payload, "name")}
      class={[
        "ax-transition flex min-w-0 flex-col",
        !@grouped && "rounded-card bg-card shadow-card-sm",
        Type.at(:prose),
        @status == "error" && "text-on-destructive"
      ]}
    >
      <Collapsible.collapsible
        id={@call_id}
        class="ax-arrive group/tool block min-w-0"
        data-collapsible="tool-call"
        data-client-state="transcript.calls"
        data-client-attribute="open"
        data-client-member={@call_id}
      >
        <%!-- One truncated line: readers scan calls. --%>
        <Collapsible.collapsible_trigger
          id={"#{@call_id}-trigger"}
          class="ax-focus ax-transition flex min-h-ax-700 w-full min-w-0 items-center gap-ax-100 rounded-card py-ax-150 pr-ax-150 pl-ax-300 text-left ax-wash-hover"
        >
          <%!-- What the call did, in a sentence. The named file is a button when
                its text was recorded: it shows the short path and sends the
                full one. `phx-no-format` because line breaks would render. --%>
          <span
            data-part="tool-name"
            class={[
              "min-w-0 flex-1 truncate text-label",
              (@status == "error" && "text-on-destructive") || "text-foreground"
            ]}
            phx-no-format
          >{@lead}<button :if={@named && @openable?} id={"studio-transcript-tool-#{@event.run_id}-#{@event.seq}-file"} type="button" data-part="tool-file" data-openable="true" title={@whole} phx-click="open_transcript_file" phx-value-path={@file_path} phx-value-shown={@project_path} class="ax-focus rounded-sm underline decoration-dotted underline-offset-2 hover:decoration-solid">{@shown}</button><span :if={@named && !@openable?} data-part="tool-file" data-openable="false" title={@whole}>{@shown}</span>{@tail}</span>
          <%!-- Status in words for screen readers; colour alone is not
                enough. --%>
          <span class="sr-only" data-part="tool-status" data-status={@status}>
            {State.words(@status_view)}
          </span>
        </Collapsible.collapsible_trigger>
        <%!-- The `:if`s are on the children, so a running call opens the same
              way before and after its result arrives. --%>
        <Collapsible.collapsible_content
          id={"studio-transcript-tool-#{@event.run_id}-#{@event.seq}-content"}
          class="pr-ax-150 pb-ax-150 pl-ax-300"
        >
          <%!-- Code, coloured by the Code tab's editor. `data-source` is an
                attribute so CodeMirror stays out of `app.js`. --%>
          <div
            id={"studio-transcript-tool-#{@event.run_id}-#{@event.seq}-detail"}
            phx-hook=".ToolDetail"
            data-part="tool-detail"
            data-source={@editor_bundle}
            data-path={@named}
            class="flex min-w-0 flex-col gap-ax-75 border-l border-border pl-ax-150"
          >
            <%!-- The full path, then what the call was given. The `$` prompt is
                  for `Bash` only. --%>
            <span
              :if={@path}
              data-part="tool-path"
              class="block min-w-0 break-all font-mono text-muted-foreground"
            >{@path}</span>
            <div :if={@command} class="flex min-w-0 items-start gap-ax-50">
              <span
                :if={@shell?}
                aria-hidden="true"
                class="select-none font-mono text-muted-foreground/70"
              >$</span>
              <%!-- `phx-update="ignore"`: patches would undo the colouring. --%>
              <code
                id={"studio-transcript-tool-#{@event.run_id}-#{@event.seq}-command"}
                phx-update="ignore"
                data-part="tool-command"
                data-shell={to_string(@shell?)}
                class="block min-w-0 flex-1 break-all font-mono text-muted-foreground"
              >{@command}</code>
            </div>
            <%!-- Shown once `status` gives an outcome, even when empty. --%>
            <span
              :if={@status in ["ok", "error"]}
              id={"studio-transcript-tool-#{@event.run_id}-#{@event.seq}-result"}
              phx-update="ignore"
              data-part="tool-result"
              class="block min-w-0 whitespace-pre-wrap break-all font-mono text-muted-foreground"
            >{@result}</span>
          </div>
        </Collapsible.collapsible_content>
      </Collapsible.collapsible>
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".ToolDetail">
      import hook from "@/js/studio/transcript/tool_detail.js";
      export default hook;
    </script>
    """
  end

  attr(:said, :string, required: true, doc: "What the narrating call said.")

  defp narration_prose(assigns) do
    ~H"""
    <div
      data-part="transcript-prose"
      class="ax-markdown break-words text-chat text-foreground-secondary"
    >
      {markdown(@said)}
    </div>
    """
  end

  # A sub-agent's turn, collapsed by default so it does not push the role's
  # own answer off screen. Its own `Collapsible` root, keyed by the event.
  attr(:event, :map, required: true, doc: "The sub-agent's own `:model_output` row.")
  attr(:view, :any, required: true, doc: "The row's `prose_view/2` answer.")
  attr(:parent, :string, required: true, doc: "The `tool_use_id` of the call that spawned it.")

  attr(:role, :string,
    default: nil,
    doc: "The name the spawning call recorded, if it recorded one."
  )

  defp sub_agent_turn(assigns) do
    ~H"""
    <div
      id={"studio-transcript-subagent-#{@event.run_id}-#{@event.seq}-wrapper"}
      data-part="sub-agent-turn"
      data-parent-tool-use-id={@parent}
      data-role={@role}
      class={"flex flex-col gap-ax-50 border-l-2 border-border pl-ax-200 #{Type.at(:annotation)}"}
    >
      <Collapsible.collapsible
        id={"studio-transcript-subagent-#{@event.run_id}-#{@event.seq}"}
        class="ax-arrive"
      >
        <Collapsible.collapsible_trigger
          id={"studio-transcript-subagent-#{@event.run_id}-#{@event.seq}-trigger"}
          class="ax-focus ax-transition flex flex-wrap items-baseline gap-ax-100 rounded-sm"
        >
          <%!-- The name the spawning call recorded, never the model's claim. --%>
          <span data-part="sub-agent-name" class="font-medium text-foreground">
            {@role || gettext("sub-agent")}
          </span>
          <span data-part="sub-agent-hint" class="text-muted-foreground">
            {gettext("answered")}
          </span>
        </Collapsible.collapsible_trigger>
        <Collapsible.collapsible_content
          id={"studio-transcript-subagent-#{@event.run_id}-#{@event.seq}-content"}
          class="pt-ax-50"
        >
          <div
            id={"studio-transcript-subagent-prose-#{@event.run_id}-#{@event.seq}"}
            data-part="transcript-prose"
            class="ax-markdown break-words text-chat text-foreground-secondary"
          >
            <.prose view={@view} seq={@event.seq} run_id={@event.run_id} />
          </div>
        </Collapsible.collapsible_content>
      </Collapsible.collapsible>
    </div>
    """
  end

  attr(:event, :map, required: true, doc: "The `:model_output` row being drawn.")
  attr(:view, :any, required: true, doc: "The row's `prose_view/2` answer.")

  defp role_prose(assigns) do
    ~H"""
    <%!-- Expanded, no clamp. The stable `id` stops morphdom rebuilding drawn
          words (flicker). --%>
    <div
      id={"studio-transcript-prose-#{@event.run_id}-#{@event.seq}"}
      data-part="transcript-prose"
      phx-hook=".WordCascade"
      class="ax-markdown break-words text-chat text-foreground-secondary"
    >
      <.prose view={@view} seq={@event.seq} run_id={@event.run_id} />
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".WordCascade">
      import hook from "@/js/studio/transcript/word_cascade.js";
      export default hook;
    </script>
    """
  end

  # --- a reply the role wrote for a parser, drawn for a person ----------------

  # Roles reply in JSON, drawn as the thing it describes, never raw braces.
  # Generic over the shape, so an unlisted reply shape still draws.
  attr(:view, :any, required: true, doc: "One `prose_view/2` answer.")
  attr(:run_id, :string, required: true, doc: "The opening event's run, for the row's stable id.")
  attr(:seq, :integer, required: true, doc: "The opening event's seq, for the row's stable id.")

  defp prose(%{view: {:markdown, text, :settled}} = assigns) do
    assigns = assign(assigns, :text, text)

    ~H"""
    {markdown(@text)}
    """
  end

  # The same prose, still being written: repaired, then rendered with words
  # wrapped so the entrance plays only on new ones. Same `MDEx` options as the
  # settled render, so both match byte for byte.
  defp prose(%{view: {:markdown, text, :arriving}} = assigns) do
    assigns = assign(assigns, :text, text)

    ~H"""
    {arriving_markdown(@text)}
    """
  end

  # A reply a registered pane draws, given its own reading and that reading
  # as markdown.
  defp prose(%{view: {:pane, pane, reading}} = assigns) do
    assigns = assign(assigns, pane: pane, reading: reading)

    ~H"""
    {@pane.render(%{reading: @reading, html: markdown(@reading), __changed__: nil})}
    """
  end

  # A JSON reply not yet closed, drawn as a state rather than half an object.
  defp prose(%{view: {:writing, true, _text}} = assigns) do
    ~H"""
    <p data-part="prose-writing" class="text-muted-foreground">{gettext("Writing…")}</p>
    """
  end

  # Settled and unreadable: the raw reply stays behind a disclosure as
  # diagnostic evidence.
  defp prose(%{view: {:writing, false, text}} = assigns) do
    assigns = assign(assigns, :text, text)

    ~H"""
    <div
      id={"studio-transcript-unreadable-#{@run_id}-#{@seq}-wrapper"}
      data-part="prose-unreadable"
      class={"flex flex-col gap-ax-50 #{Type.at(:annotation)}"}
    >
      <Collapsible.collapsible id={"studio-transcript-unreadable-#{@run_id}-#{@seq}"}>
        <Collapsible.collapsible_trigger
          id={"studio-transcript-unreadable-#{@run_id}-#{@seq}-trigger"}
          class="ax-focus ax-transition rounded-sm text-left"
        >
          <span class="font-medium text-foreground">
            {gettext("This reply did not parse — show what the model sent")}
          </span>
        </Collapsible.collapsible_trigger>
        <Collapsible.collapsible_content
          id={"studio-transcript-unreadable-#{@run_id}-#{@seq}-content"}
          class="pt-ax-50"
        >
          <pre class="min-w-0 whitespace-pre-wrap break-all font-mono text-muted-foreground"><%= @text %></pre>
        </Collapsible.collapsible_content>
      </Collapsible.collapsible>
    </div>
    """
  end

  # Drawn like a settled reply so fields do not move when the last chunk lands.
  # The caption matters: a half-written question would read as the whole one.
  defp prose(%{view: {:arriving, decoded}} = assigns) do
    assigns = assign(assigns, :value, decoded)

    ~H"""
    <div data-part="prose-structured" data-arriving="true" class="flex flex-col gap-ax-200">
      <.json_node value={@value} />
      <p data-part="prose-arriving" class={"#{Type.at(:annotation)} text-muted-foreground"}>
        {gettext("Still writing…")}
      </p>
    </div>
    """
  end

  defp prose(%{view: {:structured, decoded}} = assigns) do
    assigns = assign(assigns, :value, decoded)

    ~H"""
    <div data-part="prose-structured" class="flex flex-col gap-ax-200">
      <.json_node value={@value} />
    </div>
    """
  end

  # A map draws as a `<dl>`: values vary too much in height for a table.
  attr(:value, :any, required: true, doc: "One decoded JSON value, drawn as the thing it is.")

  defp json_node(%{value: value} = assigns) when is_map(value) do
    assigns = assign(assigns, :pairs, ordered(value))

    ~H"""
    <dl data-part="prose-fields" class="flex flex-col gap-ax-150">
      <div :for={{key, value} <- @pairs} class="flex flex-col gap-ax-50">
        <dt
          data-part="prose-field"
          data-field={key}
          class={"#{Type.at(:annotation)} text-muted-foreground"}
        >
          {humanise(key)}
        </dt>
        <dd class="text-foreground">
          <.json_node value={value} />
        </dd>
      </div>
    </dl>
    """
  end

  defp json_node(%{value: []} = assigns) do
    ~H"""
    <p class="text-muted-foreground">{gettext("None.")}</p>
    """
  end

  defp json_node(%{value: value} = assigns) when is_list(value) do
    ~H"""
    <ul data-part="prose-list" class="flex list-disc flex-col gap-ax-100 pl-ax-300">
      <li :for={item <- @value}>
        <.json_node value={item} />
      </li>
    </ul>
    """
  end

  defp json_node(%{value: nil} = assigns) do
    ~H"""
    <span class="text-muted-foreground">—</span>
    """
  end

  # Model strings go through `markdown/1`, unlike platform notes.
  defp json_node(%{value: value} = assigns) when is_binary(value) do
    ~H"""
    {markdown(@value)}
    """
  end

  defp json_node(assigns) do
    ~H"""
    {to_string(@value)}
    """
  end

  # JSON decoding loses the model's key order, so summary-like keys lead and
  # assumptions/notes trail; the rest sort alphabetically.
  @lead ~w(summary approach questions surfaces)
  @trail ~w(assumptions notes)

  defp ordered(map) do
    {lead, rest} = Enum.split_with(Map.to_list(map), fn {key, _v} -> key in @lead end)
    {trail, middle} = Enum.split_with(rest, fn {key, _v} -> key in @trail end)

    Enum.sort_by(lead, fn {key, _v} -> Enum.find_index(@lead, &(&1 == key)) end) ++
      Enum.sort_by(middle, &elem(&1, 0)) ++
      Enum.sort_by(trail, fn {key, _v} -> Enum.find_index(@trail, &(&1 == key)) end)
  end

  defp humanise(key) when is_binary(key) do
    key |> String.replace(["_", "-"], " ") |> String.capitalize()
  end

  defp humanise(key), do: to_string(key)

  # `Presenter.json_shaped?/1` first: prose such as `null` decodes but is text.
  defp prose_view(payload, panes) do
    text = Presenter.field(payload, "text")

    cond do
      not is_binary(text) ->
        {:markdown, text, :settled}

      pane_view(payload, text, panes) ->
        pane_view(payload, text, panes)

      # Only the payload says whether the row is still arriving.
      not Presenter.json_shaped?(text) ->
        {:markdown, text, if(Presenter.streaming?(payload), do: :arriving, else: :settled)}

      true ->
        # The settled reading is all-or-nothing: a salvaged prefix would pass
        # part of a plan off as the plan.
        case Jason.decode(PartialJson.strip_fence(text)) do
          {:ok, decoded} when is_map(decoded) or is_list(decoded) ->
            {:structured, decoded}

          # Unclosed while streaming, broken otherwise; the payload says which.
          _unreadable ->
            partial_view(payload, text)
        end
    end
  end

  # A design variant's reply, read by the `:design_variant` pane the product
  # registers. Only with a `variant_id`: other prose may contain `<`.
  defp pane_view(payload, text, %Panes{} = panes) do
    with id when is_binary(id) and id != "" <- Presenter.field(payload, "variant_id"),
         pane when not is_nil(pane) <- Panes.artifact(panes, :design_variant),
         {:ok, reading} <- pane.read(text) do
      {:pane, pane, reading}
    else
      _not_a_design_document -> nil
    end
  end

  defp pane_view(_payload, _text, _no_panes), do: nil

  # The partial reply read as the one it is becoming, only while streaming.
  # `Presenter.arriving_key()` holds the last readable prefix, so a shorter
  # reading never replaces what is on screen.
  defp partial_view(payload, text) do
    with true <- Presenter.streaming?(payload),
         view when not is_nil(view) <-
           Presenter.arriving_view(text, Map.get(payload, Presenter.arriving_key())) do
      {:arriving, view}
    else
      _nothing_readable_yet -> {:writing, Presenter.streaming?(payload), text}
    end
  end

  # One set of options for both the streaming and settled renders.
  @extension [strikethrough: true, table: true, autolink: true, tasklist: true]
  @markdown [extension: @extension, render: [escape: true, hardbreaks: true]]

  # Assistant prose, as markdown. `escape: true` is the security property: raw
  # HTML shows as text. Unparseable text is handed through, escaped by HEEx.
  defp markdown(text) when is_binary(text) do
    case MDEx.to_html(text, @markdown) do
      {:ok, html} -> Phoenix.HTML.raw(html)
      {:error, _reason} -> text
    end
  end

  defp markdown(other), do: other

  # `markdown/1` for arriving text: `PartialMarkdown.complete/1` closes what
  # the prefix left open, then `WordSpans.wrap/1` marks words for the entrance.
  # An unparseable prefix falls back to the settled render of the original.
  defp arriving_markdown(text) when is_binary(text) do
    with {:ok, document} <-
           MDEx.parse_document(PartialMarkdown.complete(text), extension: @extension),
         {:ok, html} <- MDEx.to_html(WordSpans.wrap(document), @markdown) do
      Phoenix.HTML.raw(html)
    else
      _unrenderable -> markdown(text)
    end
  end

  defp arriving_markdown(other), do: markdown(other)

  @label_keys ~w(role outcome state terminal_cause failed_stage)

  # `Wording.run_sentence/2`, falling back to `@label_keys` for a kind it has
  # no rule for, so no facts are dropped.
  defp progress_label(%{kind: kind, payload: payload}, panes) do
    case Wording.run_sentence(kind, payload, panes) do
      "" -> raw_label(kind, payload)
      sentence -> sentence
    end
  end

  defp raw_label(kind, payload) do
    detail =
      @label_keys
      |> Enum.map(&labelled(&1, scalar(Presenter.field(payload, &1))))
      |> Enum.reject(&(&1 in [nil, ""]))
      |> Enum.join(" ")

    String.trim(to_string(kind) <> " " <> detail)
  end

  # Known values take words from `Lagrange.Engine.Role` and
  # `Lagrange.Engine.TerminalCause`; unknown ones print as they arrived.
  defp labelled(_key, nil), do: nil

  defp labelled(key, value) when key in ~w(role failed_stage),
    do: enum_label(Lagrange.Engine.Role, value)

  defp labelled(key, value) when key in ~w(outcome terminal_cause),
    do: enum_label(Lagrange.Engine.TerminalCause, value)

  defp labelled(_key, value), do: value

  defp enum_label(type, value) do
    case type.match(value) do
      {:ok, matched} -> type.label(matched)
      :error -> value
    end
  end

  # A label is a word: maps and lists are dropped.
  defp scalar(value) when is_binary(value), do: value
  defp scalar(value) when is_atom(value) and not is_nil(value), do: to_string(value)
  defp scalar(value) when is_number(value), do: to_string(value)
  defp scalar(_other), do: nil

  defp result(value, root),
    do: value |> Wording.relative(root) |> Presenter.detail() |> Wording.relative(root)

  # The agent's label for the call, else its description,
  # else a derived sentence.
  defp tool_sentence(payload) do
    case Enum.find(
           [Presenter.field(payload, "label"), Presenter.field(payload, "description")],
           &(is_binary(&1) and String.trim(&1) != "")
         ) do
      nil ->
        Wording.tool_sentence(Presenter.field(payload, "name"), Presenter.field(payload, "input"))

      written ->
        String.trim(written)
    end
  end

  # The sentence, split around the file it names so the name draws as its own
  # element. A sentence naming no file draws as written.
  @tones ~w(pink cyan orange green yellow turquoise)

  defp tone(name, lanes),
    do: Enum.find_value(Enum.zip(lanes, @tones), fn {lane, tone} -> lane == name && tone end)

  defp sentence_parts(sentence, nil), do: {sentence, nil, ""}

  defp sentence_parts(sentence, path) do
    case String.split(sentence, path, parts: 2) do
      [lead, tail] -> {lead, path, tail}
      _absent -> {sentence, nil, ""}
    end
  end
end
