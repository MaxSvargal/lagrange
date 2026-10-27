defmodule LagrangeWeb.Shell.TranscriptRow do
  @moduledoc """
  One row of the transcript, as a unit the framework can decline to redraw
  (`studio/FR-186/S2`, `/S3`).

  A `LiveComponent` and not a function component: the transcript streams TURNS,
  so every event of an active run re-inserts the turn holding it, and the rows
  inside were a comprehension that re-sent all fifteen to change one. A
  component whose assigns are identical produces NO diff -- its markup is not
  re-sent, morphdom never visits it, and its prose does not go back through
  `MDEx`.

  It holds no state and defines no `handle_event/3`: every event inside a row
  targets the LiveView that owns the run, the open-disclosure set and the file
  table, because a component answering its own events would hold a second copy
  of the reader's answer.

  ⚠️ The `<li>`'s `id`, `data-*` attributes and class are the transcript's DOM
  contract; changing them changes the contract, not just the redraw.
  """
  @moduledoc tier: :internal
  use Phoenix.LiveComponent

  alias LagrangeWeb.Shell.Transcript
  alias LagrangeWeb.Shell.Transcript.Presenter
  alias LagrangeWeb.Shell.Type

  # ⚠️ `__changed__: nil` is required: `assign/3` refuses a bare map, and this
  # `render/1` runs only when its assigns changed. A plain remote call, since
  # `<Transcript.transcript_row />` would close a compile cycle.
  @impl Phoenix.LiveComponent
  def render(assigns) do
    ~H"""
    <li
      id={Presenter.row_dom_id(@row)}
      data-part={Presenter.row_part(@row)}
      data-kind={@row.kind}
      data-seq={@row.seq}
      data-authored-by={Presenter.authored_by(@row.kind)}
      class={Type.at(:prose)}
    >
      {Transcript.transcript_row(%{event: @row, panes: assigns[:panes], __changed__: nil})}
    </li>
    """
  end
end
