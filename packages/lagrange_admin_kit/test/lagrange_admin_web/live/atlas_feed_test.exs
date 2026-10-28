defmodule LagrangeAdminWeb.AtlasLive.FeedTest do
  @moduledoc """
  `/agents/live`'s snapshot is read once per TTL, by one socket at a time, and
  broadcast to the rest (`admin-console/FR-027`).
  """
  use ExUnit.Case, async: true

  alias LagrangeAdminWeb.AtlasLive.Feed

  setup do
    topic = "atlas-feed-test-#{System.unique_integer([:positive])}"
    feed = start_supervised!({Feed, name: nil, ttl_ms: 60_000, topic: topic})
    Phoenix.PubSub.subscribe(LagrangeAdminKit.TestPubSub, topic)
    %{feed: feed}
  end

  defp elsewhere(fun) do
    %Task{pid: pid} = task = Task.async(fun)
    ref = Process.monitor(pid)
    result = Task.await(task)
    assert_receive {:DOWN, ^ref, :process, ^pid, _reason}
    result
  end

  @tag subject: "LagrangeAdminWeb.AtlasLive.Feed/one-socket-reads-while-the-others-wait"
  test "one socket reads while the others wait, and its snapshot reaches them all", %{feed: feed} do
    assert Feed.checkout(feed) == {:read, nil}
    assert elsewhere(fn -> Feed.checkout(feed) end) == {:wait, nil}

    assert Feed.publish(%{at: 1}, feed) == :ok
    assert_receive {Feed, %{at: 1}}

    assert elsewhere(fn -> Feed.checkout(feed) end) == {:fresh, %{at: 1}}
  end

  @tag subject: "LagrangeAdminWeb.AtlasLive.Feed/a-reader-that-dies-or-gives-up"
  test "a reader that dies or gives up frees the read", %{feed: feed} do
    assert elsewhere(fn -> Feed.checkout(feed) end) == {:read, nil}
    assert Feed.checkout(feed) == {:read, nil}

    assert Feed.release(feed) == :ok
    assert elsewhere(fn -> Feed.checkout(feed) end) == {:read, nil}
  end

  @tag subject: "LagrangeAdminWeb.AtlasLive.Feed/a-ttl-of-0-shares-nothing"
  test "a TTL of 0 shares nothing" do
    feed = start_supervised!({Feed, name: nil, ttl_ms: 0}, id: :unshared)

    assert Feed.checkout(feed) == {:read, nil}
    assert elsewhere(fn -> Feed.checkout(feed) end) == {:read, nil}
    assert Feed.publish(%{at: 1}, feed) == :ok
    assert Feed.checkout(feed) == {:read, nil}
  end
end
