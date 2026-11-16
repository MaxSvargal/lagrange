defmodule LagrangeWeb.Shell.Transcript.RevisionAndLaneWordsTest do
  @moduledoc """
  The words the transcript presenter draws for a failed revision and for a
  candidate's ending, and the lane each designer's notices fold into.
  """
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias LagrangeWeb.Shell.Panes
  alias LagrangeWeb.Shell.Transcript
  alias LagrangeWeb.Shell.Transcript.Presenter

  defmodule WordingPane do
    @moduledoc false
    def render(assigns), do: assigns

    def label({:revision_failure, "producer_lost"}), do: "The designer lost its place."
    def label({:harness_subtype, "variant_ended", "complete"}), do: "Design is ready"
    def label(_key), do: nil
  end

  defp revision(reason) do
    %{
      __metadata__: %{},
      id: 7,
      state: :failed,
      instruction: "make it blue",
      reason: reason,
      inserted_at: ~U[2026-01-01 00:00:00Z],
      completed_at: ~U[2026-01-01 00:01:00Z]
    }
  end

  defp failure_text(reason, panes) do
    [revision(reason)]
    |> then(&Presenter.fold([], [], nil, &1, [], [], nil, panes))
    |> Presenter.folded()
    |> Enum.flat_map(fn {_id, turn} -> turn.rows end)
    |> Enum.find(&(&1.kind == :platform_note))
    |> get_in([:payload, "text"])
  end

  @tag scenario: "web-shell/FR-441/S1"
  test "a pane that words the failure replaces the engine's detail" do
    panes = Panes.new!(artifacts: %{words: WordingPane})

    text = failure_text(%{"subtype" => "producer_lost", "detail" => "raw engine detail"}, panes)

    assert text =~ "The designer lost its place."
    refute text =~ "raw engine detail"
  end

  @tag scenario: "web-shell/FR-441/S2"
  test "with no pane wording the failure the detail is carried" do
    text =
      failure_text(%{"subtype" => "producer_lost", "detail" => "the build ran out of room"}, nil)

    assert text =~ "The revision failed. Nothing changed."
    assert text =~ "the build ran out of room"

    unworded = Panes.new!(artifacts: %{words: WordingPane})

    assert failure_text(%{"subtype" => "other", "detail" => "kept detail"}, unworded) =~
             "kept detail"
  end

  defp notice(seq, designer, subtype, outcome \\ nil) do
    payload = %{"subtype" => subtype, "designer" => designer, "variant_id" => designer}
    payload = if outcome, do: Map.put(payload, "outcome", outcome), else: payload
    %{kind: :harness_event, run_id: "r1", seq: seq, stage_id: nil, payload: payload}
  end

  defp turns(events, panes \\ nil),
    do: events |> Presenter.fold([], nil, [], [], [], nil, panes) |> Presenter.folded()

  defp progress_text(row, panes) do
    render_component(&Transcript.transcript_row/1, event: row, panes: panes)
    |> LazyHTML.from_fragment()
    |> LazyHTML.text()
    |> String.trim()
  end

  @tag scenario: "web-shell/FR-442/S1"
  test "a designer's finished candidate reads finished, not thinking" do
    events = [
      notice(1, "Design 1", "thinking_tokens"),
      notice(2, "Design 1", "thinking_tokens"),
      notice(3, "Design 1", "variant_ended", "complete")
    ]

    [{_id, turn}] = turns(events)
    [row] = turn.rows

    assert row.payload["subtype"] == "variant_ended"
    assert turn.designer == "Design 1"
    assert progress_text(row, nil) == "A candidate finished"

    panes = Panes.new!(artifacts: %{words: WordingPane})
    [{_id, worded}] = turns(events, panes)
    assert progress_text(hd(worded.rows), panes) == "Design is ready"
  end

  @tag scenario: "web-shell/FR-442/S2"
  test "two designers' interleaved notices keep a progress row each" do
    events = [
      notice(1, "Design 1", "thinking_tokens"),
      notice(2, "Design 2", "thinking_tokens"),
      notice(3, "Design 1", "thinking_tokens"),
      notice(4, "Design 2", "variant_ended", "complete"),
      notice(5, "Design 2", "thinking_tokens")
    ]

    lanes = events |> turns() |> Enum.map(fn {_id, turn} -> turn.designer end)

    assert lanes == ["Design 1", "Design 2"]

    paired =
      [
        notice(1, "Design 1", "thinking_tokens"),
        notice(2, "Design 1", "variant_ended", "complete"),
        notice(3, "Design 2", "thinking_tokens"),
        notice(4, "Design 2", "thinking_tokens")
      ]
      |> turns()
      |> Enum.map(fn {_id, turn} -> {turn.designer, progress_text(hd(turn.rows), nil)} end)

    assert paired == [{"Design 1", "A candidate finished"}, {"Design 2", "Thinking"}]
  end
end
