defmodule LagrangeWeb.Shell.Waiting do
  @moduledoc """
  What the run is doing while it is not saying anything.

  ## Why a slot rather than a row

  A transcript row is something the run said; this reports that the run has
  not finished saying it, so it is not a turn, has no attribution and joins no
  stream. It lives where the next sentence would, inside the scroller after
  the last turn: it is the conversation's live edge, not a status banner, and
  the scroller already follows the stream for a reader at the bottom.

  ## Two states

    * A stage has said what it would be doing: its own lines, written in the
      same planning turn as the plan, advance one at a time and keep going
      across the gap until a later stage replaces them.
    * Nothing has been said yet: the generic label, before the run's first
      stage plans.

  The generic state is required, not a fallback: inventing a line would put
  words in a stage's mouth. It is short by design, since
  `Transcript.Presenter.waiting_lines/1` answers `nil` only until the first
  plan comes back.

  ## No spinner

  A permanently spinning ring would escape reduced motion. It is not needed:
  the rotation is a client interval, not an animation, so the line still
  advances under reduced motion, which says what is happening as well as that
  something is. Reduced motion removes only the crossfade, pulse and dot cycle.

  ## Anchors are `data-part`

  The animation classes are the stylesheet's business, so the slot, line,
  label and dots each carry a `data-part` for selectors.
  """
  @moduledoc tier: :public
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  alias LagrangeWeb.Shell.Waiting.Presenter
  alias LagrangeWeb.Shell.Type
  alias LagrangeWeb.Shell.UI.Progress

  @doc """
  The waiting slot.

  ## Options

  * `:lines` - the stage in flight's own waiting lines, or `nil` when no stage
    has offered any. `Transcript.Presenter.waiting_lines/1` computes it.
  * `:running?` - whether the run is WORKING. `LagrangeWeb.Shell.Live.Activity`
    decides this, not the button that was pressed and not
    `transcript_running?`.

  ⚠️ This is not "a run is in flight", and `studio/FR-071/S12` is the
  correction. A run parked on a decision is in flight -- it has not ended and it
  still holds the thread's slot -- and it is saying nothing, because what is
  left of it is a question for a person. The slot reported the lifecycle for as
  long as the two were the same fact; gates made them different and this is the
  half that wanted the other one.

  ⚠️ Nothing at all when the run is not working, and nothing means no element:
  `S7` says the slot shows nothing when a run reaches its ending, and a slot
  that renders itself away with a style rule is a slot whose absence a test can
  only assert by reading its styles.
  """
  attr :lines, :list, default: nil
  attr :running?, :boolean, required: true

  attr :build, :map,
    default: nil,
    doc: """
    the development application's build progress
    (`%{phase:, fraction:, done:, total:, files:}`), or `nil` when it is not
    building. Drawn whether or not the run is working, and outside the polite
    live region so a counting label is not announced on every read.
    """

  def waiting(assigns) do
    assigns = assign(assigns, :lines, Presenter.sentences(assigns.lines))

    ~H"""
    <div
      :if={@running?}
      id="studio-waiting"
      data-part="waiting"
      data-waiting-state={if @lines == [], do: "generic", else: "lines"}
      data-waiting-lines={Jason.encode!(@lines)}
      phx-hook=".WaitingRotation"
      role="status"
      aria-live="polite"
      class="mt-ax-300 flex items-center gap-ax-100"
    >
      <%!-- ⚠️ One line element, replaced in place: a polite live region
            announces changes, so a second element would build a log. --%>
      <%!-- The entrance class is declared here, not added by the hook, so the
            first line fades in with the same curve as later ones. --%>
      <span
        :if={@lines != []}
        data-part="waiting-line"
        class={"ax-waiting-enter min-w-0 truncate #{Type.at(:body)} text-muted-foreground"}
      >
        {List.first(@lines)}
      </span>
      <span
        :if={@lines == []}
        data-part="waiting-label"
        class={"ax-waiting-pulse #{Type.at(:body)} text-muted-foreground"}
      >
        {label()}<span data-part="waiting-dots" class="ax-waiting-dots" aria-hidden="true">...</span>
      </span>
    </div>
    <div
      :if={@build}
      id="studio-build-progress"
      data-part="build-progress"
      data-phase={@build.phase}
      class="mt-ax-100 flex max-w-sm flex-col gap-ax-50"
    >
      <span data-part="build-progress-label" class={"#{Type.at(:body)} text-muted-foreground"}>
        {Presenter.build_label(@build)}
      </span>
      <Progress.progress
        value={Presenter.build_percent(@build) || 0}
        indeterminate={is_nil(Presenter.build_percent(@build))}
        aria-label={Presenter.build_label(@build)}
      />
    </div>
    <%!-- The rotation is a client concern: a server timer per connected
          reader would pay for a value no reader shares. --%>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".WaitingRotation">
      import hook from "@/js/studio/waiting/waiting_rotation.js";
      export default hook;
    </script>
    """
  end

  @doc "The generic label's words, so a test names them once."
  @spec label() :: String.t()
  def label, do: dgettext("vocabulary", "Thinking")
end
