defmodule LagrangeWebKit.LiveAuthTest do
  use ExUnit.Case, async: true
  # guards: unstated -- an open view leaves on its own session's :disconnect and on no other

  import Phoenix.ConnTest, only: [build_conn: 0]
  import Phoenix.LiveViewTest

  @endpoint LagrangeWebKit.TestEndpoint

  defp mount_view(topic) do
    {:ok, view, _html} =
      live_isolated(build_conn(), LagrangeWebKit.RevocableLive, session: %{"topic" => topic})

    view
  end

  test "a :disconnect on the view's topic redirects it to sign-in" do
    topic = "session:#{System.unique_integer([:positive])}"
    view = mount_view(topic)

    Phoenix.PubSub.broadcast(LagrangeWebKit.PubSub, topic, :disconnect)

    assert_redirect(view, "/sign-in")
  end

  test "a :disconnect on another session's topic leaves the view where it is" do
    topic = "session:#{System.unique_integer([:positive])}"
    view = mount_view(topic)

    Phoenix.PubSub.broadcast(LagrangeWebKit.PubSub, "other-#{topic}", :disconnect)
    Phoenix.PubSub.broadcast(LagrangeWebKit.PubSub, topic, :unrelated)

    assert render(view) =~ "signed in"
    refute_redirected(view, "/sign-in")
  end
end
