defmodule LagrangeWeb.Shell.Live.ActivityTest do
  @moduledoc """
  `LagrangeWeb.Shell.Live.Activity`, the three states a run on screen can be in.

  Hand-built lists and maps rather than a live surface, for the reason
  `AxonnWeb.Shell.WaitingTest` gives about the slot it feeds: what
  these ask is which answer a given pair of inputs produces, and a socket
  between the inputs and the answer would only add a way for the question to be
  about something else. The surface-level grading -- that the answer reaches the
  waiting slot and the composer's corner -- is
  `AxonnWeb.Live.StudioRunControlTest`'s.

  ⚠️ The streaming conjunct is what most of this file is about, and it is not
  defensive. A `design_selection` gate opens when the designer stage returns,
  which is minutes before the designs it asks about have finished arriving.
  MEASURED 2026-09-11 on run `01a08ebe-e153`: the gate opened at 04:49:11 and
  the last variant completed at 05:01:59, with 84 `tool_call` and
  `harness_event` rows in between. A predicate that read the gate alone would
  have called a visibly busy page dead for twelve minutes.
  """
  use ExUnit.Case, async: true

  alias LagrangeWeb.Shell.Live.Activity

  @run "01a08ebe-e153-7dc7-9bf9-7d9064d73ef6"

  defp event(kind), do: %{kind: kind}

  defp documents(states) do
    states
    |> Enum.with_index(1)
    |> Map.new(fn {state, ordinal} -> {"variant-#{ordinal}", %{state: state}} end)
  end

  describe "there is no run (studio/FR-157)" do
    @tag subject: "LagrangeWeb.Shell.Live.Activity/absent-run-ended-whatever-transcript"
    test "an absent run is ended, whatever the transcript and the canvas still hold" do
      assert Activity.state([], %{}, nil) == :ended
      assert Activity.state([event(:gate_opened)], documents([:streaming]), nil) == :ended
    end
  end

  describe "a terminal event ends the run (studio/FR-043, unchanged)" do
    @tag subject: "LagrangeWeb.Shell.Live.Activity/terminal-event-beats-open-gate"
    test "the terminal event beats an open gate" do
      events = [event(:gate_opened), event(:terminal)]

      assert Activity.state(events, %{}, @run) == :ended
    end

    # A run cancelled while its lanes still generate leaves a `:streaming`
    # document beside a terminal event.
    @tag subject: "LagrangeWeb.Shell.Live.Activity/terminal-event-beats-streaming-document"
    test "the terminal event beats a streaming document" do
      events = [event(:gate_opened), event(:terminal)]

      assert Activity.state(events, documents([:streaming]), @run) == :ended
    end
  end

  describe "an answered gate puts the run back to work (studio/FR-157/S3)" do
    @tag subject: "LagrangeWeb.Shell.Live.Activity/gate-opened-followed-gate-decided"
    test "gate_opened followed by gate_decided is working" do
      events = [event(:gate_opened), event(:gate_decided)]

      assert Activity.state(events, %{}, @run) == :working
    end

    @tag subject: "LagrangeWeb.Shell.Live.Activity/second-gate-opened-after-decision"
    test "a second gate opened after a decision is awaiting again" do
      events = [
        event(:gate_opened),
        event(:gate_decided),
        event(:stage_started),
        event(:gate_opened)
      ]

      assert Activity.state(events, %{}, @run) == :awaiting_decision
    end
  end

  describe "an open gate with nothing arriving is a question (studio/FR-157/S1)" do
    @tag subject: "LagrangeWeb.Shell.Live.Activity/gate-alone-over-empty-document"
    test "a gate alone over an empty document map is awaiting" do
      assert Activity.state([event(:gate_opened)], %{}, @run) == :awaiting_decision
    end

    @tag subject: "LagrangeWeb.Shell.Live.Activity/gate-over-documents-finished-awaiting"
    test "a gate over documents that have all finished is awaiting" do
      events = [event(:stage_started), event(:plan), event(:gate_opened)]

      assert Activity.state(events, documents([:complete, :complete]), @run) ==
               :awaiting_decision

      assert Activity.state(events, documents([:complete, :failed]), @run) ==
               :awaiting_decision
    end
  end

  describe "an open gate over a live fan-out is still work (studio/FR-157/S2)" do
    @tag subject: "LagrangeWeb.Shell.Live.Activity/streaming-document-holds-surface-working"
    test "one streaming document holds the surface in working" do
      events = [event(:gate_opened)]

      assert Activity.state(events, documents([:complete, :streaming]), @run) == :working
    end

    @tag subject: "LagrangeWeb.Shell.Live.Activity/state-read-off-document-not"
    test "the state is read off the document, not off its position in the map" do
      events = [event(:gate_opened)]

      assert Activity.state(events, documents([:streaming, :complete]), @run) == :working
    end
  end

  describe "a run with no gate events at all" do
    # The whole of a run before its first gate, and the answer a surface must
    # give when it cannot establish either of the other two: a page that goes
    # quiet has to be able to point at the reason it went quiet.
    @tag subject: "LagrangeWeb.Shell.Live.Activity/working"
    test "is working" do
      events = [event(:stage_started), event(:plan), event(:model_output)]

      assert Activity.state(events, documents([:streaming]), @run) == :working
      assert Activity.state(events, %{}, @run) == :working
      assert Activity.state([], %{}, @run) == :working
    end
  end

  describe "the fold is over the sequence it is given" do
    # The fold takes the last gate event, so reversing the pair reverses the
    # answer; a set-based fold passes every other test here and fails this one.
    @tag subject: "LagrangeWeb.Shell.Live.Activity/decision-before-opening-gate-open"
    test "a decision before an opening is a gate that is open" do
      assert Activity.state([event(:gate_decided), event(:gate_opened)], %{}, @run) ==
               :awaiting_decision
    end

    @tag subject: "LagrangeWeb.Shell.Live.Activity/opening-before-decision-gate-closed"
    test "an opening before a decision is a gate that is closed" do
      assert Activity.state([event(:gate_opened), event(:gate_decided)], %{}, @run) ==
               :working
    end

    @tag subject: "LagrangeWeb.Shell.Live.Activity/events-other-kinds-between-them"
    test "events of other kinds between them change nothing" do
      events = [
        event(:gate_opened),
        event(:tool_call),
        event(:harness_event),
        event(:model_output)
      ]

      assert Activity.state(events, %{}, @run) == :awaiting_decision
    end
  end

  describe "from the run's Lagrange.Engine.Feed (studio/FR-400)" do
    alias Lagrange.Engine.Feed
    alias Lagrange.Engine.Port.RunView

    defp feed(events) do
      run = %RunView{
        id: @run,
        thread_id: "t",
        instruction: "i",
        state: :running,
        starting_stage: nil
      }

      events
      |> Enum.with_index(1)
      |> Enum.map(fn {{kind, payload}, seq} ->
        %{run_id: @run, seq: seq, kind: kind, payload: payload, stage_id: nil}
      end)
      |> then(&Feed.replay(run, &1))
    end

    @tag subject: "LagrangeWeb.Shell.Live.Activity/decided-gate-closed-run-working"
    test "a decided gate is closed: the run is working again, not awaiting" do
      opened = {:gate_opened, %{"gate_id" => "g", "kind" => "plan_approval"}}

      assert Activity.state(feed([opened]), %{}, @run) == :awaiting_decision

      assert Activity.state(feed([opened, {:gate_decided, %{"gate_id" => "g"}}]), %{}, @run) ==
               :working
    end

    @tag subject: "LagrangeWeb.Shell.Live.Activity/terminal-state-ends"
    test "a terminal state ends it" do
      assert Activity.state(feed([{:terminal, %{"state" => "failed"}}]), %{}, @run) == :ended
    end

    @tag subject: "LagrangeWeb.Shell.Live.Activity/terminal-event-ends-whatever-state"
    test "a terminal event ends it whatever state it names (studio/FR-043)" do
      assert Activity.state(feed([{:terminal, %{"state" => "succeeded"}}]), %{}, @run) == :ended
      assert Activity.state(feed([{:terminal, %{}}]), %{}, @run) == :ended
    end
  end
end
