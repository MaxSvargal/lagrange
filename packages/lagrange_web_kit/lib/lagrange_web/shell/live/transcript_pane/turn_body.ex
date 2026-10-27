defmodule LagrangeWeb.Shell.Live.TranscriptPane.TurnBody do
  @moduledoc """
  One turn's rows, held as a stream so that an event redraws the rows it
  changed and not the whole turn, which can grow with a long run.

  `LagrangeWeb.Shell.Live.TranscriptPane` passes a `body` holding only
  `Presenter.changed_rows/1`'s rows; this component appends, updates and
  deletes them in its own stream. It holds no other state and answers no
  event: row events target the LiveView.
  """
  @moduledoc tier: :internal
  use Phoenix.LiveComponent

  alias LagrangeWeb.Shell.Transcript.Presenter
  alias LagrangeWeb.Shell.TranscriptRow

  @impl Phoenix.LiveComponent
  def mount(socket),
    do: {:ok, stream_configure(socket, :rows, dom_id: &Presenter.row_dom_id/1)}

  # `body`: `%{rows:, gone:, reset?:, panes:}` from `Presenter.changed_rows/1`, or the
  # rows of a turn drawn whole (`reset?: true`).
  @impl Phoenix.LiveComponent
  def update(%{id: id, body: body}, socket) do
    socket = socket |> assign(:id, id) |> assign(:panes, Map.get(body, :panes))
    socket = Enum.reduce(body.gone, socket, &stream_delete_by_dom_id(&2, :rows, &1))
    {:ok, stream(socket, :rows, body.rows, reset: body.reset?)}
  end

  # The same `<ol>` `Transcript.transcript/1` draws, plus an id and
  # `phx-update`.
  #
  # ⚠️ A row's component id carries the turn's, so a row that moves to a
  # re-keyed turn is sent whole. Under its own id the server sends nothing
  # for it, and the browser has already removed the element.
  @impl Phoenix.LiveComponent
  def render(assigns) do
    ~H"""
    <ol
      id={@id}
      phx-update="stream"
      data-part="transcript-turn-body"
      class="flex min-w-0 max-w-full flex-col gap-ax-200"
    >
      <.live_component
        :for={{dom_id, row} <- @streams.rows}
        module={TranscriptRow}
        id={"#{@id}-#{dom_id}"}
        row={row}
        panes={@panes}
      />
    </ol>
    """
  end
end
