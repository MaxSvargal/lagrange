defmodule LagrangeWeb.Shell.Live.Activity do
  @moduledoc """
  Whether the run on screen is *working*, *awaiting a decision*, or *ended*.

  `transcript_running?` is *lifecycle*: the run has not ended and still holds
  the thread's slot, which the held-brief start reads. This is
  *activity*: work is happening now, which the waiting slot reads. A run parked
  on a gate has no terminal event and does no work.

  ⚠️ An open gate alone does not mean the run stopped working: a
  `design_selection` gate opens minutes before its designs finish streaming on
  the product's design stream, outside the pipeline.

  The answer comes from `canvas_documents`, not a read:
  the product's `Live.Studio.CanvasStream.open/1` seeds it from the
  product's variant rows on mount and folds in the stream, so it is the same
  on the live and reload paths, and a read would add a second source of truth.

  Pure: the feed and a map in, one atom out, no socket and no read.

  ⚠️ Reads `Lagrange.Engine.Feed`'s status and gate, never a scan of its events,
  so the cost does not grow with the run.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Feed

  @typedoc """
  What the run on screen is doing.

  Three values and not a second boolean beside `transcript_running?`. Two
  booleans make four combinations expressible where three are reachable, and the
  unreachable one -- ended and parked -- is the shape a stale assign takes.
  """
  @type state :: :working | :awaiting_decision | :ended

  @doc """
  The run's activity, from what the socket already holds.

  * `feed` - the tracked run's `Lagrange.Engine.Feed` (`nil` before its first
    read), or its events in sequence order.
  * `canvas_documents` - the product canvas's per-variant map.
  * `run_id` - the run the transcript is subscribed to, or `nil`.

  `:ended` when there is no run or the run has reported its terminal event
  (`studio/FR-043`: the terminal event is the authority, never the button that
  was pressed). `:awaiting_decision` when a gate is open and nothing is still
  arriving. `:working` otherwise.
  """
  @spec state(Feed.t() | [map()] | nil, map(), String.t() | nil) :: state()
  def state(_feed, _canvas_documents, nil), do: :ended
  def state(nil, canvas_documents, run_id), do: state([], canvas_documents, run_id)

  # The events arrive in sequence order and one gate is open per run at a time
  # (`engine_gates_one_open_per_run`), so the LAST gate event is the
  # whole answer: `:gate_opened` opens, `:gate_decided` closes, last write wins.
  def state(events, canvas_documents, _run_id) when is_list(events) do
    gate =
      events
      |> Enum.filter(&(&1.kind in [:gate_opened, :gate_decided]))
      |> List.last()

    fold(
      Enum.any?(events, &(&1.kind == :terminal)),
      match?(%{kind: :gate_opened}, gate),
      canvas_documents
    )
  end

  def state(%Feed{} = feed, canvas_documents, _run_id),
    do: fold(Feed.ended?(feed), feed.gate != nil, canvas_documents)

  defp fold(ended?, gate_open?, canvas_documents) do
    cond do
      ended? -> :ended
      gate_open? and not streaming?(canvas_documents) -> :awaiting_decision
      true -> :working
    end
  end

  # ⚠️ `:streaming`, not "anything not finished": an unknown state then reads as
  # quiet, so the builder sees the question instead of a spinner that never
  # stops.
  defp streaming?(canvas_documents) do
    Enum.any?(canvas_documents, fn {_id, document} -> document.state == :streaming end)
  end
end
