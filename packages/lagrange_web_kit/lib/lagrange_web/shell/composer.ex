defmodule LagrangeWeb.Shell.Composer do
  @moduledoc """
  The request-composition surface: one element in a landing position and a
  docked position.

  `position` selects the layout and nothing else: every id, `data-part`, event
  and field is identical in both, so the input and focus survive the move. The
  two are different DOM nodes; continuity comes from the shared
  `view-transition-name`, which `app.js` assigns only while a transition runs
  (it must be unique then). Only the landing form declares
  `data-view-transition="submit"`.

  The docked composer takes focus once, when the LiveView pushes
  `studio:focus-composer`; focusing on mount would steal focus on every load.
  """
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  import LagrangeWeb.Shell.UI.Form
  import LagrangeWeb.Shell.CoreComponents, only: [icon: 1]
  import LagrangeWeb.Shell.UI.Textarea

  alias LagrangeWeb.Shell.MentionMenu
  alias LagrangeWeb.Shell.SlashCommandMenu
  alias LagrangeWeb.Shell.Type
  alias LagrangeWeb.Shell.UI.Button

  attr :position, :atom,
    values: [:landing, :docked],
    required: true,
    doc: "`016-FR-011`: `:landing` is the primary element of the landing arrangement."

  attr :action, :string,
    default: nil,
    doc: """
    `studio/FR-206`, design D3. Where the form posts, for the one surface that
    has no socket to submit through: the visitor's opening screen at `/`, whose
    brief has to reach the product's `BriefController` as an ordinary request
    because only a `Plug` can write the session that then survives a mail round
    trip.

    ⚠️ **Setting this replaces the LiveView events, it does not add to them.**
    A form carrying both an `action` and a `phx-submit` submits through the
    socket and never posts, which would silently return this surface to the
    behaviour it cannot have. So `phx-submit` is emitted only when this is
    `nil` (or as `action_event`, below), and `<.form>` mints the CSRF token that
    a real POST needs.

    `phx-change` is emitted either way (`morph-the-front-door-composer-into-identity`
    7.1, design D10). A change event never submits, so it cannot take the post
    away, and without it a visitor's breadth choice, staged files and typed
    brief never reach the socket that holds them for the detour. The field's
    `phx-debounce="300"` settles it exactly as it does in the workspace.

    Everything else -- every id, every `data-part`, the field, the footer -- is
    unchanged, which is what `studio/FR-204/S1` compares between the two
    surfaces.

    `action_event` is the one way back onto the socket for such a form, and it
    only works because the post no longer depends on the browser's own submit.
    """

  attr :action_event, :string,
    default: nil,
    doc: """
    `studio/FR-206/S5`, design D3. With `action` set: the LiveView event the
    submit ALSO sends, so the surface changes state on the press instead of
    after a page load.

    ⚠️ Safe only together with `data-background-submit="alongside"`, which this
    emits beside it: `app.js` posts the form's fields to `action` with `fetch`
    before LiveView's own listener takes the event, so the session write
    `action` exists for still happens -- in the background, never as a
    navigation. Without JavaScript neither attribute does anything and the form
    posts as it always did.
    """

  attr :max_length, :integer,
    default: nil,
    doc: """
    `studio/FR-207`, design D7. The field's `maxlength`, mirroring
    the product's `BriefController.limit/0`. A courtesy to somebody typing; the
    refusal in the controller is the rule, and is what a paste or a rebuilt
    form meets.
    """

  attr :panel_id, :string,
    default: nil,
    doc: """
    `studio/FR-215`, design D7. The id the raised block carries when this
    composer is one STATE of a panel rather than the whole of it.

    The block is that panel: `studio/FR-215/S1` marks the node and reads the
    mark back after the state changes, so it has to be findable by something
    that does not change when its contents do, and it has to be the element
    carrying `bg-card`, `rounded-panel` and `shadow-surface-xl` -- a wrapper
    around it would be a second edge inside the first, which `studio/FR-039`
    forbids.

    ⚠️ The product's landing arrangement passes it on BOTH
    surfaces, not only on the front door. `studio/FR-204/S1` compares every id
    under `#studio-composer` between the visitor's surface and the workspace's
    -- the same composer, not a visitor-shaped copy -- so an id only one of them
    carries is a second composer by that measure.
    """

  attr :panel_transition_name, :string,
    default: nil,
    doc: """
    `studio/FR-215`, design D1/D7. The block's `data-view-transition-name`,
    given only where the panel changes state IN PLACE (the front door), so the
    browser morphs one box through every state.

    Deliberately separate from `panel_id`: the workspace's landing composer
    carries the id for `studio/FR-204/S1` but must NOT carry this name, or its
    first brief would morph the block instead of `#studio-composer` and the
    landing-to-project motion `studio/FR-210/S3` preserves would change.

    ⚠️ The name is INSIDE `#studio-composer`'s own declaration. `assignNames/1`
    in `app.js` searches DOWN from the armed scope (the form) before it searches
    up, so this name wins and the two are never assigned at once.
    """

  attr :composer_form, :any, required: true, doc: "An `AshPhoenix.Form` for `Run.:admit`."

  attr :draft_key, :string, default: nil, doc: "The prompt's `LagrangeWeb.Shell.Draft` key."

  attr :composer_prompt, :string,
    default: "",
    doc: "The RAW value the field carries -- see the inline note on `value`."

  attr :upload, :any,
    required: true,
    doc: """
    `attach-files-to-a-brief` 1.2 (`studio/FR-028`, D1). The LiveView's
    `:attachment` upload config. ONE config reaches both the file control and
    the drop target, which is what makes "pick a file" and "drop a file" the
    same operation rather than two that have to be kept in agreement.
    """

  attr :attachment_error, :string,
    default: nil,
    doc: "2.3. The refusal of one file, said where it was given."

  attr :queued_briefs, :list,
    default: [],
    doc: """
    The briefs submitted while a run was already under way, oldest first --
    the product's `Live.Studio.QueuePane`'s maps of the held messages. Empty in the
    landing position, which has no run to queue behind.
    """

  attr :run_in_flight?, :boolean,
    default: false,
    doc: """
    Whether the thread's latest run has yet to report a `:terminal` event --
    `LagrangeWeb.Shell.Transcript`'s `transcript_running?`. This is the
    run's LIFECYCLE and not its activity: a run parked on a decision has not
    ended, still holds the thread's slot, and is still stoppable, so this stays
    true across the park. Whether work is actually happening is
    `run_activity`.

    While it is true, the run is `:working` and the composer is empty, the
    trailing corner stops the run rather than starting one. A brief typed into the composer takes the
    corner back, because the corner offers ONE control and the
    one a person reaches for is the one that acts on what they just wrote.
    """

  attr :run_activity, :atom,
    default: :working,
    doc: """
    What the run on screen is doing -- `LagrangeWeb.Shell.Live.Activity`'s
    `:working`, `:awaiting_decision` or `:ended`.

    The corner offers the stop only while this is `:working`.
    A run with every step finished and waiting on "Build the application" is not
    `:working`, and a stop drawn there is one `Lagrange.Engine.Pause` can only
    refuse with `:no_open_stage`.

    Defaults to `:working` so a caller that passes no activity keeps the corner
    it had before this attr existed.
    """

  attr :addressee, :map,
    default: nil,
    doc: """
    The addressee tag as the product's `Live.Studio.Chip`
    draws it: `%{addressee:, label:, value:, mentions:}`, `addressee`
    encoded, `mentions` what `@` offers. Nil draws no tag -- the landing position, where
    there is no conversation and every sentence is a new brief.
    """

  attr :project_badge, :string,
    default: nil,
    doc: "The open project's name while the next send starts a new conversation in it."

  attr :sending?, :boolean,
    default: false,
    doc: "Whether a sentence this tab sent is still being read; the corner offers stop."

  attr :building?, :boolean,
    default: true,
    doc: "Whether the coder is the role at work, so the stop names the build rather than the run."

  attr :run_paused?, :boolean,
    default: false,
    doc: """
    Whether that run is parked on a `:paused` gate.

    ⚠️ This is the one signal that outranks `run_in_flight?` at the corner. A
    paused run has not ended, so the lifecycle says "still stoppable" -- and
    there is nothing left to stop, because the person already stopped it. The
    corner turns into the resume instead (`studio/FR-158`, `studio/FR-208`):
    the same position, the one control, now saying the other half of the act.

    ⚠️ Not folded into `run_in_flight?` by the caller. That value is read by the
    queue and by the corner, and a paused run genuinely is in flight for the
    queue -- it still holds the thread's slot.
    """

  attr :slash_commands, :list,
    default: [],
    doc: """
    `studio/FR-274`: the slash commands the server offers in this
    conversation, `[%{name:, description:}]`, from
    the product's slash commands. Drawn by `SlashCommandMenu.menu/1`.
    """

  attr :dictation, :map,
    default: nil,
    doc: """
    Transcription's availability, `%{available?:, detail:}`,
    or `nil` where dictation is off. Unavailable, the voice control says
    `detail` and asks for no microphone.
    """

  slot :attachments,
    doc: "What the brief carries, drawn above the field inside the drop target."

  slot :controls, doc: "The footer's leading controls, after the attach control."

  def composer(assigns) do
    # One value for the trailing corner, so two controls at once cannot happen.
    assigns =
      assign(
        assigns,
        :trailing,
        trailing_control(
          assigns.sending?,
          assigns.run_in_flight?,
          assigns.run_paused?,
          assigns.run_activity,
          assigns.composer_prompt
        )
      )
      |> assign(:stop_label, stop_label(assigns.sending?, assigns.building?))

    ~H"""
    <div
      id="studio-composer"
      data-part="composer"
      data-position={@position}
      phx-hook=".ComposerFocus"
      data-view-transition-name="studio-composer"
      class={
        [
          "ax-transition",
          # No `mx-auto`: an auto margin computes to an undeclared fractional
          # spacing value. The landing composer is left-aligned.
          @position == :landing && "w-full max-w-2xl",
          @position == :docked && "w-full"
        ]
      }
    >
      <%!-- Multi-line, because a brief is a paragraph. The variant count records
        intent only: it reaches the product's variant count, and
        `start_run` starts exactly one `Run`. A real spending adapter
        would need a cost disclosure here. --%>
      <%!-- An `AshPhoenix.Form` for `Run`'s `:admit`; the field is its
        `instruction`. `value` is passed explicitly: the cast value is trimmed,
        and a refused submit must hand back what was typed. --%>
      <.form
        for={@composer_form}
        action={@action}
        method={@action && "post"}
        phx-submit={if(@action, do: @action_event, else: "start_run")}
        data-background-submit={@action && @action_event && "alongside"}
        phx-change="edit_prompt"
        id="studio-composer-form"
        data-view-transition={@position == :landing && "submit"}
      >
        <%!-- What the tag showed at send time, so the send goes where the
              person saw it addressed, or nowhere if that is gone. --%>
        <input
          :if={@addressee}
          type="hidden"
          name="shown_addressee"
          value={@addressee.addressee}
        />
        <.form_item class="space-y-ax-75">
          <.form_label for="studio-composer-prompt" class="sr-only">{gettext("Prompt")}</.form_label>
          <%!-- One surface: attachments, field, footer. The block owns ground,
                padding and the one focus indicator; the field draws none. No
                border: `shadow-surface-xl` rings the edge. `rounded-panel` and
                `p-ax-200` are concentric; change both or neither. --%>
          <%!-- The whole block is the drop target, sharing `@upload.ref`. --%>
          <div
            id={@panel_id}
            data-part="composer-block"
            data-view-transition-name={@panel_transition_name}
            phx-drop-target={@upload.ref}
            class="ax-transition relative flex flex-col gap-ax-100 rounded-panel bg-card p-ax-200 shadow-surface-xl focus-within:ax-focus"
          >
            <%!-- Queued briefs come first: they precede whatever is in the
                  field. They are the builder's own text with controls, not
                  platform sentences, which belong in the transcript. --%>
            <ul
              :if={@queued_briefs != []}
              data-part="composer-queue"
              class="flex flex-col gap-ax-050"
            >
              <li
                :for={brief <- @queued_briefs}
                id={"studio-queued-brief-#{brief.id}"}
                {LiveOptimistic.shows("queued-brief-#{brief.id}", value: "removed", attribute: "data-removed")}
                data-part="composer-queued-brief"
                data-brief-id={brief.id}
                data-sending={to_string(Map.get(brief, :sending?, false))}
                class="ax-transition flex items-center gap-ax-050 rounded-md border border-dashed border-input bg-muted/40 py-ax-025 pl-ax-075 pr-ax-025"
              >
                <span class="contents text-muted-foreground">
                  <.icon
                    name="lucide-list"
                    class="size-4 shrink-0"
                  />
                </span>
                <span
                  data-part="composer-queued-brief-text"
                  class={"min-w-0 flex-1 truncate #{Type.at(:prose)} text-muted-foreground"}
                >
                  {brief.prompt}
                </span>
                <span
                  :if={Map.get(brief, :sending?, false)}
                  data-part="composer-queued-brief-sending"
                  class={"shrink-0 #{Type.at(:prose)} text-muted-foreground"}
                >
                  {gettext("Sending...")}
                </span>
                <%!-- Interrupts the working run at a safe point with this
                      brief. Only while working: a paused or waiting run has
                      nothing executing to interrupt. --%>
                <button
                  :if={
                    @run_in_flight? and not @run_paused? and @run_activity == :working and
                      not Map.get(brief, :sending?, false)
                  }
                  type="button"
                  data-part="composer-queued-brief-send-now"
                  phx-click="send_queued_brief_now"
                  phx-value-id={brief.id}
                  class="phx-click-loading:animate-pulse ax-transition inline-flex size-6 shrink-0 items-center justify-center rounded text-muted-foreground ax-wash-hover hover:text-accent-foreground focus-visible:ax-focus"
                >
                  <span class="sr-only">{gettext("Interrupt the build and send this now")}</span>
                  <.icon name="lucide-arrow-up" class="size-3.5" />
                </button>
                <button
                  :if={not Map.get(brief, :sending?, false)}
                  type="button"
                  data-part="composer-queued-brief-edit"
                  phx-click="edit_queued_brief"
                  phx-value-id={brief.id}
                  class="ax-transition inline-flex size-6 shrink-0 items-center justify-center rounded text-muted-foreground ax-wash-hover hover:text-accent-foreground focus-visible:ax-focus"
                >
                  <span class="sr-only">{gettext("Edit this brief")}</span>
                  <.icon name="lucide-pencil" class="size-3.5" />
                </button>
                <button
                  :if={not Map.get(brief, :sending?, false)}
                  type="button"
                  id={"studio-queued-brief-remove-#{brief.id}"}
                  data-part="composer-queued-brief-remove"
                  phx-value-id={brief.id}
                  {LiveOptimistic.remove("remove_queued_brief", "queued-brief-#{brief.id}",
                    attribute: "data-pressed"
                  )}
                  class="ax-transition inline-flex size-6 shrink-0 items-center justify-center rounded text-muted-foreground ax-wash-hover hover:text-accent-foreground focus-visible:ax-focus"
                >
                  <span class="sr-only">{gettext("Remove this brief from the queue")}</span>
                  <.icon name="lucide-x" class="size-3.5" />
                </button>
              </li>
            </ul>
            {render_slot(@attachments)}
            <SlashCommandMenu.menu commands={@slash_commands} />
            <MentionMenu.menu :if={@addressee} handles={@addressee[:mentions] || []} />
            <.addressee_tag
              :if={@addressee || @project_badge}
              addressee={@addressee}
              project_badge={@project_badge}
            />
            <input
              type="hidden"
              id="studio-composer-element-refs"
              name="element_refs"
              phx-update="ignore"
              value=""
            />
            <div
              id="studio-composer-tags"
              data-part="composer-tags"
              phx-update="ignore"
              data-remove-label={gettext("Remove")}
              hidden
              class="ax-composer-tags pointer-events-none absolute overflow-hidden"
            >
            </div>
            <.form_control>
              <%!-- `placeholder` shows before the hook mounts;
                    `data-placeholder` is the hook's animated copy (landing
                    only). `bare`: the block draws edge, fill and focus. No `max-h-*`: `growField()` in
                    `.ComposerFocus` computes the ceiling. --%>
              <.textarea
                field={@composer_form[:instruction]}
                value={@composer_prompt}
                id="studio-composer-prompt"
                phx-hook={@draft_key && "LagrangeWeb.Shell.Layout.Draft"}
                data-draft-key={@draft_key}
                rows="1"
                maxlength={@max_length}
                phx-debounce="300"
                placeholder={placeholder_at_rest()}
                data-placeholder={@position == :landing && placeholder_copy()}
                text_size="prompt"
                face="bare"
                class="px-ax-65 pb-ax-85 focus-visible:outline-none"
              />
            </.form_control>
            <%!-- The footer. Offered options are a hint; the product's lanes
              validates count and width independently, from the same ranges. --%>
            <div
              data-part="composer-footer"
              class="flex flex-wrap items-end justify-between gap-ax-100"
            >
              <%!-- `studio/FR-534`: the controls wrap onto another line in a
                    narrow column; `ms-auto` keeps the trailing cluster at the
                    end of whichever line it lands on. --%>
              <div
                data-part="composer-actions"
                class="flex min-w-0 flex-wrap items-center gap-ax-75"
              >
                <%!-- The input's label, so the platform supplies keyboard and
                      assistive behaviour; the input is `sr-only` to stay
                      focusable. Accepted kinds and size come from the upload
                      config, never from here. --%>
                <label
                  for={@upload.ref}
                  data-part="composer-attach"
                  class={[
                    Button.button_variant(%{variant: "secondary", size: "icon-sm"}),
                    "shrink-0 cursor-pointer focus-within:ax-focus"
                  ]}
                >
                  <span class="sr-only">{gettext("Attach a file")}</span>
                  <.icon name="lucide-plus" class="size-4" />
                  <.live_file_input upload={@upload} class="sr-only" />
                </label>
                {render_slot(@controls)}
              </div>
              <%!-- The trailing corner, chosen by `data-trailing`. Send is
                    disabled for an empty (trimmed) brief, by the socket and
                    then by the hook, since `phx-debounce` lags typing. Typing
                    opens the send slot and pushes voice left; stop and resume
                    replace, following server state. No `gap`: it lives inside
                    `w-trailing-slot` so it collapses with the wrapper. --%>
              <div
                data-part="composer-trailing"
                data-trailing={@trailing}
                data-run-in-flight={to_string(@run_in_flight?)}
                data-run-paused={to_string(@run_paused?)}
                class="group/trailing ms-auto flex shrink-0 items-center"
              >
                <%!-- `aria-disabled` and a title, never `disabled`, so the
                      control stays reachable and announces itself
                      unavailable. The hook's state is written through
                      `this.js()`, so a patch keeps it; the meter and the
                      live region are the hook's own. --%>
                <div
                  :if={@trailing in [:voice, :send, :queue]}
                  id="studio-composer-dictation"
                  data-part="composer-dictation"
                  data-dictation={if dictating?(@dictation), do: "available", else: "unavailable"}
                  data-copy={dictation_copy()}
                  phx-hook=".Dictation"
                  class="group/dictation flex shrink-0 items-center gap-ax-50"
                >
                  <div
                    id="studio-composer-dictation-meter"
                    data-part="composer-dictation-meter"
                    phx-update="ignore"
                    class="hidden items-center gap-ax-50 group-data-[recording]/dictation:flex"
                  >
                    <span aria-hidden="true" class="flex items-center gap-px">
                      <span
                        :for={_bar <- 1..4}
                        data-part="composer-dictation-level"
                        class="ax-dictation-level w-0.5 bg-current"
                      />
                    </span>
                    <span
                      data-part="composer-dictation-elapsed"
                      class="text-body-xs tabular-nums text-muted-foreground"
                    >0:00</span>
                    <Button.button
                      data-part="composer-dictation-cancel"
                      type="button"
                      variant="ghost"
                      size="icon-sm"
                      title={gettext("Cancel dictation")}
                    >
                      <.icon name="lucide-x" class="size-4" />
                      <span class="sr-only">{gettext("Cancel dictation")}</span>
                    </Button.button>
                  </div>
                  <Button.button
                    data-part="composer-dictation-retry"
                    type="button"
                    variant="ghost"
                    size="icon-sm"
                    hidden
                    title={gettext("Retry transcription")}
                  >
                    <.icon name="lucide-rotate-ccw" class="size-4" />
                    <span class="sr-only">{gettext("Retry transcription")}</span>
                  </Button.button>
                  <Button.button
                    id="studio-composer-voice"
                    data-part="composer-voice"
                    type="button"
                    variant="secondary"
                    size="icon-sm"
                    aria-disabled={to_string(!dictating?(@dictation))}
                    aria-pressed={dictating?(@dictation) && "false"}
                    aria-describedby="studio-composer-dictation-status"
                    title={dictation_title(@dictation)}
                    class="shrink-0"
                  >
                    <.icon name="lucide-mic" class="size-4 group-data-[recording]/dictation:hidden" />
                    <.icon
                      name="lucide-square"
                      class="hidden size-3.5 group-data-[recording]/dictation:block"
                    />
                    <span class="sr-only">{gettext("Dictate")}</span>
                  </Button.button>
                  <span
                    id="studio-composer-dictation-status"
                    data-part="composer-dictation-status"
                    phx-update="ignore"
                    aria-live="polite"
                    class="sr-only"
                  >{dictation_status(@dictation)}</span>
                </div>
                <%!-- The wrapper carries the motion: `ax-control` and
                      `ax-transition` on one element cancel each other. --%>
                <div
                  data-part="composer-send-slot"
                  class={
                    [
                      "ax-transition flex w-0 shrink-0 justify-end overflow-hidden",
                      "group-data-[trailing=send]/trailing:w-trailing-slot",
                      # During a run a typed sentence goes where the addressee
                      # chip says, so the slot opens as for a send.
                      "group-data-[trailing=queue]/trailing:w-trailing-slot"
                    ]
                  }
                >
                  <%!-- `inverse` keeps the accent unspent. An empty brief or
                        a file still arriving disables it. --%>
                  <span class="ax-send-slide flex">
                    <Button.button
                      type="submit"
                      variant="inverse"
                      size="icon-sm"
                      id="studio-composer-submit"
                      data-part="composer-submit"
                      data-uploading={uploading?(@upload)}
                      disabled={String.trim(@composer_prompt || "") == "" or uploading?(@upload)}
                      class="shrink-0"
                    >
                      <.icon name="lucide-arrow-up" class="size-4" />
                      <span class="sr-only">
                        {if @run_in_flight?,
                          do: gettext("Send to the running role"),
                          else: gettext("Send")}
                      </span>
                    </Button.button>
                  </span>
                </div>
                <%!-- Pauses: `Lagrange.Engine.Pause.request/2` parks the stage on
                      a `:paused` gate. No end control: an unresumed build ends
                      at the gate's deadline. --%>
                <Button.button
                  :if={@trailing == :stop}
                  type="button"
                  variant="inverse"
                  size="icon-sm"
                  phx-click="stop_run"
                  id="studio-composer-stop"
                  data-part="composer-stop"
                  title={@stop_label}
                  class="shrink-0 phx-click-loading:w-auto phx-click-loading:px-ax-100"
                >
                  <.icon name="lucide-square-filled" class="size-3.5 phx-click-loading:hidden" />
                  <span class="sr-only phx-click-loading:hidden">{@stop_label}</span>
                  <span class={"hidden phx-click-loading:inline #{Type.at(:prose)}"}>
                    {gettext("Stopping…")}
                  </span>
                </Button.button>
                <%!-- Resumes a paused build with no sentence; typing turns the
                      corner back into a send that resumes with it. Hence the
                      send arrow. --%>
                <Button.button
                  :if={@trailing == :resume}
                  type="button"
                  variant="inverse"
                  size="icon-sm"
                  phx-click="resume_run"
                  id="studio-composer-resume"
                  data-part="composer-resume"
                  class="shrink-0"
                >
                  <.icon name="lucide-arrow-up" class="size-4" />
                  <span class="sr-only">{gettext("Resume the build")}</span>
                </Button.button>
              </div>
            </div>
          </div>
          <%!-- A refused file is reported beside the composer, not in a flash
                or the transcript. --%>
          <p
            :if={@attachment_error}
            role="alert"
            data-part="composer-attachment-error"
            class={"#{Type.at(:prose)} text-on-destructive"}
          >
            {@attachment_error}
          </p>
          <.form_message
            field={@composer_form[:instruction]}
            role="alert"
            data-part="composer-field-error"
          />
        </.form_item>
      </.form>
      <%!-- A native `<dialog>` via `showModal()`. Client-only, filled from the
            DOM as it opens; `phx-update="ignore"` keeps a patch from closing
            it. --%>
      <dialog
        id="studio-composer-attachment-viewer"
        data-part="composer-attachment-viewer"
        phx-hook=".AttachmentViewer"
        phx-update="ignore"
        aria-label={gettext("Attachment preview")}
        class="m-auto max-h-[90dvh] w-[min(56rem,92vw)] rounded-xl border border-border bg-popover p-ax-200 text-popover-foreground shadow-floating backdrop:bg-scrim"
      >
        <div class="flex flex-col gap-ax-200">
          <div class="flex items-center gap-ax-100">
            <span data-part="viewer-name" class={"min-w-0 flex-1 truncate #{Type.at(:label)}"}></span>
            <span
              data-part="viewer-count"
              class={"tabular-nums text-muted-foreground #{Type.at(:body)}"}
            ></span>
            <button
              type="button"
              data-viewer="close"
              class="ax-transition inline-flex size-8 items-center justify-center rounded-md text-muted-foreground ax-wash-hover hover:text-accent-foreground ax-focus"
            >
              <span class="sr-only">{gettext("Close preview")}</span>
              <.icon name="lucide-x" class="size-5" />
            </button>
          </div>
          <div class="relative flex items-center justify-center">
            <img
              data-part="viewer-image"
              alt=""
              class="max-h-[75dvh] max-w-full rounded-lg object-contain"
            />
            <div
              data-part="viewer-file"
              hidden
              class="flex min-h-48 flex-col items-center justify-center gap-ax-100 px-ax-400 text-muted-foreground"
            >
              <.icon name="lucide-file" class="size-12" />
              <span
                data-part="viewer-file-name"
                class={"max-w-full truncate text-foreground #{Type.at(:label)}"}
              ></span>
              <a
                data-part="viewer-file-link"
                target="_blank"
                rel="noopener"
                class={"ax-transition underline underline-offset-2 hover:text-foreground ax-focus #{Type.at(:body)}"}
              >
                {gettext("Open the file")}
              </a>
            </div>
            <button
              type="button"
              data-viewer="prev"
              class="ax-transition absolute start-ax-100 inline-flex size-10 items-center justify-center rounded-lg bg-background/80 text-foreground shadow-raised hover:bg-background ax-focus disabled:hidden"
            >
              <span class="sr-only">{gettext("Previous attachment")}</span>
              <.icon name="lucide-chevron-left" class="size-5" />
            </button>
            <button
              type="button"
              data-viewer="next"
              class="ax-transition absolute end-ax-100 inline-flex size-10 items-center justify-center rounded-lg bg-background/80 text-foreground shadow-raised hover:bg-background ax-focus disabled:hidden"
            >
              <span class="sr-only">{gettext("Next attachment")}</span>
              <.icon name="lucide-chevron-right" class="size-5" />
            </button>
          </div>
        </div>
      </dialog>
      <%!-- The page-wide drop surface and the field's paste route into the
            same upload as the file control. --%>
      <div
        id="studio-composer-file-drop"
        data-part="composer-file-drop"
        data-upload={@upload.name}
        data-active="false"
        popover="manual"
        phx-hook=".FileDrop"
        phx-update="ignore"
        aria-hidden="true"
        class="pointer-events-none fixed inset-0 m-0 flex h-dvh max-h-none w-dvw max-w-none items-center justify-center border-0 bg-background/55 bg-linear-to-br from-primary/10 via-transparent to-positive/10 p-0 text-foreground opacity-0 backdrop-blur-md transition-opacity duration-entrance data-[active=true]:opacity-100"
      >
        <div class="flex flex-col items-center gap-ax-150 rounded-panel bg-card/80 px-ax-400 py-ax-300 shadow-floating">
          <.icon name="lucide-file-up" class="size-10" />
          <p class={Type.at(:title)}>{gettext("Drop the file to attach it to the message")}</p>
        </div>
      </div>
      <%!-- No run-level errors here: they go to `TranscriptPane.note/3`. The
        field's own refusals stay in `.form_message` above. --%>
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".FileDrop">
      import hook from "@/js/studio/composer/file_drop.js";
      export default hook;
    </script>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".AttachmentViewer">
      import hook from "@/js/studio/composer/attachment_viewer.js";
      export default hook;
    </script>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".Dictation">
      import hook from "@/js/studio/composer/dictation.js";
      export default hook;
    </script>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".ComposerFocus">
      import hook from "@/js/studio/composer/composer_focus.js";
      export default hook;
    </script>
    """
  end

  # `trailing_control/4` picks the corner's one control. Paused is matched
  # first (a parked run is in flight and would be offered pause again). For a
  # run in flight, activity decides the empty corner: working gets stop,
  # waiting gets voice; typed text queues.
  attr :addressee, :map, default: nil
  attr :project_badge, :string, default: nil

  # Where a part with no mention goes if sent now (`studio/FR-235`), at the top
  # left of the field, after the project a new conversation opens in.
  # Not a control: no list, no pick, nothing to activate
  # (`/S7`). Mentions and commands change where words go.
  defp addressee_tag(assigns) do
    ~H"""
    <div data-part="addressee" class="flex min-w-0 items-center gap-ax-50 px-ax-65 pt-ax-50">
      <span
        :if={@project_badge}
        id="studio-composer-project"
        data-part="composer-project"
        class={[
          "ax-pill-soft inline-flex min-w-0 items-center gap-ax-50 rounded-md px-ax-100 py-ax-25",
          Type.at(:annotation)
        ]}
      >
        <.icon name="lucide-folder" class="size-3 shrink-0" />
        <span class="truncate">{@project_badge}</span>
      </span>
      <span
        :if={@addressee}
        id="studio-addressee-chip"
        data-part="addressee-tag"
        data-addressee={@addressee.addressee}
        aria-live="polite"
        class={[
          "ax-pill-soft inline-block max-w-full truncate rounded-md px-ax-100 py-ax-25",
          Type.at(:annotation)
        ]}
      >
        {gettext("to %{addressee}", addressee: @addressee.label)}
      </span>
    </div>
    """
  end

  defp stop_label(true, _building?), do: gettext("Stop")
  defp stop_label(false, true), do: gettext("Pause the build")
  defp stop_label(false, false), do: gettext("Pause the run")

  defp trailing_control(true, in_flight?, paused?, activity, prompt) do
    if String.trim(prompt || "") == "",
      do: :stop,
      else: trailing_control(in_flight?, paused?, activity, prompt)
  end

  defp trailing_control(false, in_flight?, paused?, activity, prompt),
    do: trailing_control(in_flight?, paused?, activity, prompt)

  defp trailing_control(_in_flight?, true, _activity, prompt) do
    if String.trim(prompt || "") == "", do: :resume, else: :send
  end

  defp trailing_control(true, _paused?, :working, prompt) do
    if String.trim(prompt || "") == "", do: :stop, else: :queue
  end

  defp trailing_control(true, _paused?, _waiting, prompt) do
    if String.trim(prompt || "") == "", do: :voice, else: :queue
  end

  defp trailing_control(false, _paused?, _activity, prompt) do
    if String.trim(prompt || "") == "", do: :voice, else: :send
  end

  # The animated placeholder: a fixed stem and tails the hook retypes. The copy
  # lives here in gettext and reaches the hook as data. Functions, not module
  # attributes, so it is translated at render time.
  defp placeholder_stem,
    do: gettext("Ask %{product}", product: Lagrange.Platform.Config.product_name())

  defp placeholder_tails do
    [
      gettext("to sketch a pricing page"),
      gettext("for three takes on this layout"),
      gettext("to make the header feel calmer"),
      gettext("what this flow is missing"),
      gettext("to try a warmer palette")
    ]
  end

  # Derived from the stem: what shows before the hook mounts.
  defp placeholder_at_rest, do: placeholder_stem() <> "..."

  defp dictating?(%{available?: true}), do: true
  defp dictating?(_dictation), do: false

  defp dictation_title(%{available?: true}), do: gettext("Dictate")
  defp dictation_title(dictation), do: dictation_status(dictation)

  defp dictation_status(%{available?: true}), do: nil
  defp dictation_status(%{detail: detail}) when is_binary(detail), do: detail
  defp dictation_status(_dictation), do: gettext("Dictation is not available here.")

  defp dictation_copy do
    Phoenix.json_library().encode!(%{
      dictate: gettext("Dictate"),
      stop: gettext("Stop dictation"),
      recording: gettext("Recording. Enter stops and inserts the text, Escape cancels."),
      notice:
        gettext(
          "Recording. Your voice is sent to the transcription provider to become text, and is not kept."
        ),
      transcribing: gettext("Transcribing..."),
      inserted: gettext("Dictated text inserted."),
      cancelled: gettext("Dictation cancelled. Nothing was sent."),
      busy: gettext("The last dictation is still being transcribed."),
      unsupported: gettext("This browser cannot record audio for dictation."),
      denied:
        gettext(
          "The microphone is blocked. Allow it in your browser's site settings, next to the address bar, then try again."
        ),
      noMicrophone: gettext("No microphone could be opened. Check that one is connected."),
      nothingHeard: gettext("Nothing was heard, so nothing was inserted."),
      partLost: gettext("Part of the dictation was not transcribed. Retry it to fill the gap."),
      gap: gettext("[not transcribed]")
    })
  end

  defp uploading?(upload),
    do: Enum.any?(upload.entries, &(&1.valid? and not &1.done?))

  defp placeholder_copy,
    do: Phoenix.json_library().encode!(%{stem: placeholder_stem(), tails: placeholder_tails()})
end
