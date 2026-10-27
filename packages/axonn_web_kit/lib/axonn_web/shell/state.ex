defmodule AxonnWeb.Shell.State do
  @moduledoc """
  The Studio surface's state vocabulary: five states, one component, and one
  table per surface saying which of the five each of its own values is.
  One shared vocabulary means a failure reads the same on every surface,
  instead of each file keeping a private label table. A product surface the
  shell does not know passes its own table to `view/2`.

  ## The five states

  | State | What it asserts | Canonical words |
  |---|---|---|
  | `:in_progress` | started, not settled | In progress |
  | `:terminal_success` | settled, and it is what was wanted | Done |
  | `:terminal_failure` | settled, and it is not | Failed |
  | `:partial` | some of it happened and the rest has not | Partial |
  | `:unavailable` | the platform cannot say, **and why** | *the reason* |

  `:unavailable` has no canonical words: `state_indicator/1` raises without a
  reason, because an empty "we do not know" region looks the same as a
  component that failed to render.

  ## Outcome, not lifecycle

  The five classify an outcome, not a lifecycle: sandbox `:running` and
  `:stopped` are both `:terminal_success`, and their text tells them apart.
  Domain lifecycles keep their own values (`data-preview-state` still carries
  all seven sandbox statuses); the five add whether the thing went well.

  ## Surfaces, and the sets they can reach

  `surfaces/0` is data so that each surface's key set can be checked against
  the independent module that defines what that surface can be handed:

  | Surface | Its values come from |
  |---|---|
  | `:tool_call` | `Axonn.Engine.RunEvent.Validations.TranscriptPayload.statuses/0`, plus `nil` |
  | `:sandbox` | `ExSandbox.Mechanism.status/0` |
  | `:conversation` | the product's run status |
  | `:preview_poll` | this module -- the panel's own disclosure vocabulary, which no domain defines |

  ## What is deliberately not here

  A control's own busy text (`phx-disable-with="Saving…"`). That labels the
  button just pressed, not a thing's state, and is gone when the reply lands.
  """
  use Phoenix.Component

  import AxonnWeb.Shell.UI.Helpers, only: [dynamic: 1]

  alias AxonnWeb.Shell.Rhythm
  import AxonnWeb.Shell.CoreComponents, only: [icon: 1]
  use Gettext, backend: AxonnWeb.Gettext
  alias AxonnWeb.Shell.UI.Tooltip

  @states [:in_progress, :terminal_success, :terminal_failure, :partial, :unavailable]

  @canonical %{
    in_progress: dgettext_noop("studio", "In progress"),
    terminal_success: dgettext_noop("studio", "Done"),
    terminal_failure: dgettext_noop("studio", "Failed"),
    partial: dgettext_noop("studio", "Partial")
  }

  # One glyph per state, beside the words and never instead of them.
  #
  # ⚠️ The icon is `aria-hidden` on purpose: the state's text sits right beside
  # it, and naming the icon too would announce every indicator twice.
  #
  # `in_progress` is a static glyph, not a spinner, so it stays within the
  # reduced-motion guarantee.
  @glyph %{
    in_progress: "lucide-refresh-cw",
    terminal_success: "lucide-circle-check",
    terminal_failure: "lucide-triangle-alert",
    partial: "lucide-circle-minus",
    unavailable: "lucide-circle-question-mark"
  }

  # The one place a state's colour is decided. Colour is never the carrier,
  # but failure still deserves a colour. It sits on a dot, Spectrum's
  # StatusLight: a status is a condition, not a label, and an 8px dot takes
  # far less attention than five filled badges.
  #
  # ⚠️ Use the semantic status roles (`positive`, `informative`, ...), never
  # `primary`/`secondary`: readers know them from other Spectrum surfaces.
  @tone %{
    in_progress: "bg-informative",
    terminal_success: "bg-positive",
    terminal_failure: "bg-destructive",
    partial: "bg-notice",
    unavailable: "bg-muted-foreground"
  }

  # The same decision for a dot, whose whole surface is its fill. Two of the
  # five share `text-muted-foreground` above and do not share a fill here:
  # `:in_progress` earns a distinct one because the dot is what a person
  # watching a sandbox start actually looks at. Nothing's *meaning* rests on
  # any of it -- `state_dot/1` renders the state's words beside the mark, and
  # the mark is `aria-hidden` -- so this table decides emphasis, not content.
  @mark %{
    in_progress: "bg-notice",
    terminal_success: "bg-positive",
    terminal_failure: "bg-destructive",
    partial: "bg-notice/60",
    unavailable: "bg-muted-foreground/40"
  }

  @tool_call %{
    "invoked" => {:in_progress, dgettext_noop("studio", "running")},
    "ok" => {:terminal_success, dgettext_noop("studio", "ok")},
    "error" => {:terminal_failure, dgettext_noop("studio", "failed")},
    nil => {:unavailable, dgettext_noop("studio", "no status was reported for this call")}
  }

  # The sandbox vocabulary: one label per state and no two alike. `:absent`
  # and `:unknown` are the pair most easily confused, and they say opposite
  # things -- one is "there is no
  # sandbox", the other is "there is one and the mechanism could not tell us
  # about it". Both are `:unavailable`, and the reason is what
  # keeps them apart.
  @sandbox %{
    absent: {:unavailable, dgettext_noop("studio", "No sandbox — never started")},
    provisioned: {:partial, dgettext_noop("studio", "Provisioned — not started yet")},
    starting: {:in_progress, dgettext_noop("studio", "Starting")},
    waiting_for_capacity:
      {:partial, dgettext_noop("studio", "Waiting for room — starts on its own")},
    running: {:terminal_success, dgettext_noop("studio", "Running")},
    stopping: {:in_progress, dgettext_noop("studio", "Stopping")},
    stopped: {:terminal_success, dgettext_noop("studio", "Stopped")},
    unknown: {:unavailable, dgettext_noop("studio", "State could not be read")}
  }

  @conversation %{
    # ⚠️ `:queued` is `:partial`, not `:in_progress`: an admitted run is not a
    # running one, and the dot a person watches for movement must not claim
    # there is any.
    queued: {:partial, dgettext_noop("studio", "Queued — not started yet")},
    in_progress: {:in_progress, dgettext_noop("studio", "In progress")},
    awaiting_decision: {:partial, dgettext_noop("studio", "Awaiting a decision")},
    completed: {:terminal_success, dgettext_noop("studio", "Completed")},
    failed: {:terminal_failure, dgettext_noop("studio", "Failed")},
    cancelled: {:terminal_failure, dgettext_noop("studio", "Cancelled")},
    unknown: {:unavailable, dgettext_noop("studio", "Status could not be read")}
  }

  # ⚠️ No "checking" state on purpose: announcing every poll cycle in a
  # `role="status"` region is noise. A person is told the state, and told
  # when it changed, never that a read is in flight.
  @preview_poll %{
    unconfirmed:
      {:unavailable, dgettext_noop("studio", "No sandbox state has been confirmed yet.")},
    refused:
      {:unavailable,
       dgettext_noop(
         "studio",
         "This environment's sandbox is not available in this organization."
       )},
    stale:
      {:partial,
       dgettext_noop(
         "studio",
         "This may no longer be current — the last status check has not come back."
       )}
  }

  @surfaces %{
    tool_call: @tool_call,
    sandbox: @sandbox,
    conversation: @conversation,
    preview_poll: @preview_poll
  }

  @typedoc "One of the five states every Studio surface reports in."
  @type state :: :in_progress | :terminal_success | :terminal_failure | :partial | :unavailable

  @typedoc "A surface whose own values this module maps onto the five."
  @type surface :: :tool_call | :sandbox | :conversation | :preview_poll

  @typedoc "A state and the words that carry it, ready for `state_indicator/1`."
  @type view :: %{state: state(), label: String.t() | nil, reason: String.t() | nil}

  @doc "The five states, in the order the moduledoc's table states them."
  @spec states() :: [state()]
  def states, do: @states

  @doc "Every surface's value-to-state table, keyed by surface."
  @spec surfaces() :: %{surface() => map()}
  def surfaces, do: @surfaces

  @doc """
  What one of a surface's own values renders as.

      iex> AxonnWeb.Shell.State.view(:sandbox, :running)
      %{state: :terminal_success, label: "Running", reason: nil}

      iex> AxonnWeb.Shell.State.view(:conversation, :unknown)
      %{state: :unavailable, label: nil, reason: "Status could not be read"}

  Raises on a value the surface does not declare. A surface that acquires an
  eighth value has to say what it means here, rather than rendering it as a
  blank -- which is the failure `AxonnWeb.Browser.StateCompletenessTest` exists
  to make loud.
  """
  @spec view(surface() | %{term() => {state(), String.t()}}, term()) :: view()
  def view(surface, value) when is_atom(surface),
    do: view(Map.fetch!(@surfaces, surface), value, surface)

  def view(table, value) when is_map(table), do: view(table, value, :table)

  defp view(table, value, surface) do
    case Map.fetch(table, value) do
      {:ok, {:unavailable, reason}} ->
        %{state: :unavailable, label: nil, reason: translated(reason)}

      {:ok, {state, label}} ->
        %{state: state, label: translated(label), reason: nil}

      :error ->
        raise ArgumentError, """
        #{inspect(surface)} was handed #{inspect(value)}, which its state table
        does not declare.

        Declared: #{inspect(Map.keys(table))}

        Add the value to that surface's state table and say which of #{inspect(@states)} it is. A value that reaches
        the surface undeclared renders as nothing, and an empty region is
        indistinguishable from a component that did not render at all.
        """
    end
  end

  @doc """
  The words one view carries, with no presentation around them.

      iex> AxonnWeb.Shell.State.words(%{state: :terminal_success, label: "ok", reason: nil})
      "ok"

  ## Why this is public

  A caller that has room for the words and no room for the dot -- a transcript
  row in a card of fifteen -- would otherwise write its own table, and a second
  table is how the vocabulary comes to disagree with itself. This is the
  indicator's own `text!/1`, exported rather than copied, so a state that
  changes its words changes them everywhere at once.

  ⚠️ Not a licence to render a state as bare text where there is room for the
  indicator. `studio/FR-162` still wants the second channel wherever it fits.
  """
  @spec words(view()) :: String.t()
  def words(view), do: text!(view)

  @doc """
  A view built from a reason this module cannot know in advance.

  For the one case a table cannot cover: a refusal whose sentence comes back
  from the domain. The state is still one of the five and the reason is still
  required, so the guarantee does not weaken -- only the wording is supplied by
  the caller instead of by the table.
  """
  @spec unavailable(String.t()) :: view()
  def unavailable(reason), do: %{state: :unavailable, label: nil, reason: reason}

  @doc """
  A `:terminal_failure` whose words come back from the domain rather than a
  table -- a refused action's own sentence.
  """
  @spec failure(String.t()) :: view()
  def failure(label), do: %{state: :terminal_failure, label: label, reason: nil}

  @doc """
  A determinate state whose words this module supplies.

  The four states that are not `:unavailable` have canonical words, so a
  caller that has nothing more specific to say does not have to invent
  anything.
  """
  @spec determinate(state(), String.t() | nil) :: view()
  def determinate(state, label \\ nil) when state != :unavailable,
    do: %{state: state, label: label, reason: nil}

  attr(:view, :map,
    required: true,
    doc: """
    `%{state:, label:, reason:}` -- built by `view/2` from a surface's table, or
    by `unavailable/1`, `failure/1` or `determinate/2` where the words come
    from the domain rather than from a table.

    One map rather than three attributes, so the three cannot be passed
    separately and drift: a `label` that outlived the `state` it described is
    exactly the confident wrong answer this component exists to prevent.
    """
  )

  attr(:tag, :string,
    default: "span",
    doc: "The element to render. `span` unless the caller needs a block."
  )

  attr(:words, :string,
    values: ~w(visible hidden),
    default: "visible",
    doc: """
    Whether the state's words are laid out or only announced. `"hidden"` keeps
    them in the accessible name and takes them out of the picture -- it never
    removes them, because `:running` and `:stopped` are one colour and two
    meanings. `state_compact/1` is the caller that wants this.
    """
  )

  attr(:class, :any, default: nil)

  attr(:rest, :global, doc: "The caller's own hooks -- `data-part`, `role`, `id`, and so on.")

  @doc """
  One state, rendered as words and as `data-state`.

      <State.state_indicator view={State.view(:sandbox, :running)} data-part="preview-state" />

  ## Why both, always

  The words are for a reader. `data-state` is for a browser assertion, which
  would otherwise have to locate the distinction by class -- the anchoring
  `AxonnWeb.Browser.SelectorDisciplineTest` forbids, for the reason it states.
  Neither substitutes for the other, and colour substitutes for neither: about
  one man in twelve cannot use it, and nobody can use it in a screen reader.

  ## The empty `data-studio-state`, and why it is not a duplicate

  `data-state` is **already spoken for**. Nineteen components in
  `AxonnWeb.Shell.UI` write it to mean `open`/`closed`,
  `checked`/`unchecked`, `collapsed`/`expanded` -- the vendored kit's
  disclosure vocabulary, which has nothing to do with this one. So
  `[data-state]` alone cannot pick a state indicator out of a rendered Studio
  page, and `AxonnWeb.Browser.StateCompletenessTest`'s sweep would end up
  judging a tooltip.

  `data-studio-state` carries no value, and carrying none is the point: it says
  *this element is a Studio state indicator* and nothing else, so it can never
  disagree with `data-state`, which says which state. Two attributes holding
  the same value would be the drift this module was written to end.

  ## The three render-time errors

  All `ArgumentError`, raised rather than rendered:

    * `:unavailable` with no reason, or a blank one. The requirement is a
      *stated* reason; a state whose text is empty is a region with nothing in
      it, and a region with nothing in it looks exactly like a bug somewhere
      else.
    * a `reason` on any other state. A reason explains an absence. Attached to
      `:terminal_failure` it would quietly become a second, parallel way to say
      what `label` says, and the two would drift.
    * a `state` outside the five. There is no sixth, and a component that
      rendered one would be reporting a distinction nothing else on the surface
      can read.
  """
  @spec state_indicator(map()) :: Phoenix.LiveView.Rendered.t()
  def state_indicator(assigns) do
    view = assigns.view

    assigns =
      assigns
      |> assign(:text, text!(view))
      |> assign(:state, view.state)
      |> assign(:tone, tone!(view.state))
      |> assign(:glyph, glyph!(view.state))

    ~H"""
    <%!-- A **StatusLight**: a filled dot, the
          words, and nothing else. The vocabulary did not change -- the same
          five states, the same words, the same `data-state` and the same empty
          `data-studio-state` the completeness sweep locates them by -- only
          the rendering did.

          `as={@tag}` became a plain `.dynamic` for the same reason the Badge
          carried one: a state is a `<span>` inside a sentence and a `<p>`
          where it is the whole line. --%>
    <.dynamic
      tag={@tag}
      data-studio-state=""
      data-state={@state}
      class={["inline-flex items-center", Rhythm.gap(:control), @class]}
      {@rest}
    >
      <%!-- ⚠️ `aria-hidden`, and the words beside it are not optional: colour
            is a second channel for the text, never a substitute.

            `size-status-dot` is Spectrum's medium dot (10px, 12px at touch),
            not `size-ax-100`, which is the small one. --%>
      <span
        aria-hidden="true"
        data-part="status-dot"
        class={["size-status-dot shrink-0 rounded-full", @tone]}
      />
      <%!-- Kept. The glyph is what carries the
            distinction to a reader who cannot see the dot's colour AND is
            skimming rather than reading -- a channel the dot cannot replace
            precisely because colour is the thing it varies. --%>
      <.icon name={@glyph} class="size-4 shrink-0" />
      <%!-- ⚠️ `sr-only`, never `hidden`: the words are the accessible name.
            `words="hidden"` removes only their room; `sr-only` leaves the
            flex flow, so the gap closes too. --%>
      <span class={@words == "hidden" && "sr-only"}>{@text}</span>
    </.dynamic>
    """
  end

  attr(:view, :map,
    required: true,
    doc: "As `state_indicator/1`'s -- the same view, rendered in less room."
  )

  attr(:class, :any, default: nil, doc: "Classes for the wrapper, not for the mark.")

  attr(:rest, :global,
    doc: """
    The caller's own hooks. They land on the **indicator**, not on the wrapper,
    so `data-part` continues to name the element that carries `data-state` --
    the same element it named before this presentation existed.
    """
  )

  @doc """
  One state as a small filled mark and its own words.

      <State.state_dot view={State.view(:sandbox, :running)} data-part="preview-state" />

  ## A presentation of `state_indicator/1`, not a second vocabulary

  The mark is `aria-hidden` decoration and the indicator beside it is the
  unmodified component, so a dot cannot come to disagree with the words next to
  it, and cannot acquire a state the table does not declare. The indicator's
  rules hold exactly as they do anywhere else;
  what the dot adds is that a heading can carry one per environment without
  turning into a list of sentences.

  ⚠️ **The mark is never the only carrier.** A caller that wants the compact
  form without the words wants `state_indicator/1` with the words visually
  hidden, not this component with its text removed -- `:running` and
  `:stopped` are one colour and two meanings, and there is no fill that tells
  them apart.
  """
  @spec state_dot(map()) :: Phoenix.LiveView.Rendered.t()
  def state_dot(assigns) do
    # `tone!/1` is what rejects a sixth state, here as everywhere else.
    assigns =
      assign(assigns, :mark, Map.get(@mark, assigns.view.state) || tone!(assigns.view.state))

    ~H"""
    <span class={["inline-flex items-center gap-ax-50", @class]}>
      <span
        aria-hidden="true"
        data-part="state-dot-mark"
        class={["size-2 shrink-0 rounded-full", @mark]}
      ></span>
      <.state_indicator view={@view} {@rest} />
    </span>
    """
  end

  attr(:id, :string,
    required: true,
    doc: "The tooltip's id. A list of these needs one per row, not one per list."
  )

  attr(:view, :map, required: true, doc: "As `state_indicator/1`'s.")

  attr(:side, :string,
    values: ~w(top right bottom left),
    default: "top",
    doc: "Where the words appear relative to the mark."
  )

  attr(:class, :string, default: nil, doc: "Classes for the wrapper, not for the indicator.")

  attr(:rest, :global,
    doc: """
    The caller's own hooks. They land on the **indicator**, as `state_dot/1`'s
    do, so `data-part` continues to name the element carrying `data-state`.
    """
  )

  @doc """
  One state in a row that has no room for a sentence.

      <State.state_compact
        id={"session-" <> conversation.id <> "-state"}
        view={State.view(:conversation, @status)}
        data-part="session-state"
      />

  ## This is `state_indicator/1`, not a fourth vocabulary

  The dot, the glyph, the words, the `data-state` and the empty
  `data-studio-state` are the indicator's own -- `words="hidden"` changes where
  the words are, and nothing else. So a compact status cannot come to disagree
  with the same state rendered in full beside it, and
  `AxonnWeb.Browser.StateCompletenessTest`'s sweep still finds it.

  ⚠️ **The words are hidden, never removed.** `:running` and `:stopped` share a
  colour, so the dot alone is two meanings; the glyph is the visual channel
  that tells them apart and the accessible name is the read one. What this
  presentation drops is the horizontal room, which is the only thing a session
  row can spare.

  ## Why a tooltip and not `title`

  `title` misses focus and readers and cannot be asserted. `UI.Tooltip` shows
  on focus and hover, hides on Escape, and describes its `tabindex="0"` trigger.
  """
  @spec state_compact(map()) :: Phoenix.LiveView.Rendered.t()
  def state_compact(assigns) do
    assigns = assign(assigns, :text, text!(assigns.view))

    ~H"""
    <Tooltip.tooltip id={@id} class={@class}>
      <Tooltip.tooltip_trigger
        for={@id <> "-content"}
        tabindex="0"
        class="inline-flex rounded-sm ax-focus"
      >
        <.state_indicator view={@view} words="hidden" {@rest} />
      </Tooltip.tooltip_trigger>
      <Tooltip.tooltip_content id={@id <> "-content"} side={@side}>{@text}</Tooltip.tooltip_content>
    </Tooltip.tooltip>
    """
  end

  defp glyph!(state) do
    Map.get(@glyph, state) ||
      raise ArgumentError, "#{inspect(state)} has no glyph; the five states and @glyph must agree"
  end

  defp tone!(state) do
    Map.get(@tone, state) ||
      raise ArgumentError, """
      #{inspect(state)} is not one of the Studio surface's five states.

      Declared: #{inspect(@states)}

      A sixth state is a distinction nothing else on this surface -- no guard,
      no assertion, no reader -- has any way to interpret.
      """
  end

  defp text!(%{state: :unavailable} = view) do
    reason = view[:reason]

    if is_binary(reason) and String.trim(reason) != "" do
      reason
    else
      raise ArgumentError, """
      `:unavailable` was rendered with no stated reason (`reason: #{inspect(reason)}`).

      `016-FR-003` and this change's task 3.1 both require the reason: the
      whole content of this state is why the platform cannot say, and without
      it the component renders an empty region that reads as a rendering
      failure rather than as an answer.
      """
    end
  end

  defp text!(%{state: state} = view) do
    if view[:reason] do
      raise ArgumentError, """
      #{inspect(state)} was given a `reason` (#{inspect(view[:reason])}).

      A reason belongs to `:unavailable`, which has no words of its own. On any
      other state it becomes a second way to say what `label` says, and two
      ways to say one thing is how they come to disagree.
      """
    end

    # `tone!/1` is what rejects a sixth state; reaching for it here keeps the
    # rejection in one place rather than restating the list of five.
    tone!(state)
    view[:label] || translated(Map.fetch!(@canonical, state))
  end

  defp translated(words), do: Gettext.dgettext(AxonnWeb.Gettext, "studio", words)
end
