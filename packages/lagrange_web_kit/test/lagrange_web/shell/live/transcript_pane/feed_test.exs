defmodule LagrangeWeb.Shell.Live.TranscriptPane.FeedTest do
  @moduledoc """
  The feed pushed one delivery at a
  time holds exactly what the whole list says: the oracle is the whole-list
  computation (`List.last`, `length`) over
  the concatenation of the deliveries.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias LagrangeWeb.Shell.Live.TranscriptPane.Feed

  @kinds [
    :model_output,
    :tool_call,
    :harness_event,
    :stage_started,
    :gate_opened,
    :gate_decided,
    :terminal
  ]

  defp deliveries do
    gen all(
          kinds <- list_of(member_of(@kinds), max_length: 60),
          cuts <- list_of(integer(0..60), max_length: 12)
        ) do
      events =
        kinds |> Enum.with_index(1) |> Enum.map(fn {kind, seq} -> %{kind: kind, seq: seq} end)

      {events, split(events, Enum.sort(cuts))}
    end
  end

  # The events cut at each index in `cuts`, so a delivery can be empty.
  defp split(events, cuts) do
    {parts, rest, _at} =
      Enum.reduce(cuts, {[], events, 0}, fn cut, {parts, rest, at} ->
        {part, rest} = Enum.split(rest, max(cut - at, 0))
        {[part | parts], rest, max(cut, at)}
      end)

    Enum.reverse([rest | parts])
  end

  @tag subject: "LagrangeWeb.Shell.Live.TranscriptPane.Feed/pushing-deliveries-time-holds-what"
  property "pushing deliveries one at a time holds what the whole list says (studio/FR-247)" do
    check all({events, parts} <- deliveries()) do
      feed = Enum.reduce(parts, Feed.new(), &Feed.push(&2, &1))

      assert Enum.concat(parts) == events
      assert Feed.to_list(feed) == events
      assert Feed.count(feed) == length(events)
      assert Feed.last_seq(feed) == (List.last(events) || %{})[:seq]
    end
  end

  @tag subject: "LagrangeWeb.Shell.Live.TranscriptPane.Feed/empty-feed-says-nothing-happened"
  test "an empty feed says nothing happened (studio/FR-247)" do
    feed = Feed.new()
    assert Feed.to_list(feed) == []

    assert {Feed.count(feed), Feed.last_seq(feed)} == {0, nil}
  end
end
