defmodule LagrangeWeb.Shell.Live.RunFeedCatchUpTest.FollowLive do
  @moduledoc "Follows the run it is sent, and tells the test each `handle_feed/2` delivery."
  use Phoenix.LiveView
  use LagrangeWeb.Shell.Live.RunFeed

  alias LagrangeWeb.Shell.Live.RunFeed

  @impl true
  def mount(_params, %{"scope" => scope, "test" => test}, socket),
    do: {:ok, socket |> assign(:scope, scope) |> assign(:test, test)}

  @impl true
  def handle_info({:follow, run, history}, socket),
    do: {:noreply, socket |> RunFeed.follow(run, history: history) |> elem(0)}

  def handle_info(_other, socket), do: {:noreply, socket}

  @impl RunFeed
  def handle_feed(delivered, socket) do
    send(socket.assigns.test, {:fed, Enum.map(delivered, & &1.seq)})
    socket
  end

  @impl true
  def render(assigns), do: ~H"<div></div>"
end

defmodule LagrangeWeb.Shell.Live.RunFeedCatchUpTest do
  @moduledoc """
  The events a catch-up read finds past the history reach the host's
  `handle_feed/2` once (`web-shell/FR-412`).
  """
  # Sync: shared_sandbox -- the LiveView reads the run from its own process.
  use Lagrange.Platform.DataCase, async: false

  import Phoenix.LiveViewTest

  alias Lagrange.Engine.Port.AgentRuns
  alias Lagrange.Engine.Test.Generators
  alias LagrangeWeb.Shell.Live.RunFeedCatchUpTest.FollowLive

  @endpoint LagrangeWebKit.TestEndpoint

  setup do
    {_tenant, scope} = Generators.Tenancy.tenant_with_scope()
    project = Generators.project(scope: scope)
    thread = Generators.thread(scope: scope, project: project)
    run = Generators.run(scope: scope, thread: thread, instruction: "build it")
    Enum.each(1..3, &say(scope, run, "line #{&1}"))

    {:ok, [%{run: run_view, events: history}]} =
      AgentRuns.thread_history(thread.id, scope: scope)

    {:ok, view, _html} =
      live_isolated(Phoenix.ConnTest.build_conn(), FollowLive,
        session: %{"scope" => scope, "test" => self()}
      )

    %{scope: scope, run: run, run_view: run_view, history: history, view: view}
  end

  @tag scenario: "web-shell/FR-412/S1"
  test "events written during the read reach handle_feed once", ctx do
    moved = Enum.map(1..2, &say(ctx.scope, ctx.run, "moved #{&1}"))

    follow(ctx)

    assert_receive {:fed, seqs}
    assert seqs == Enum.map(moved, & &1.seq)
    assert seqs == [List.last(ctx.history).seq + 1, List.last(ctx.history).seq + 2]
    refute_receive {:fed, _}
  end

  @tag scenario: "web-shell/FR-412/S2"
  test "the live copies of the caught-up events are not handed over again", ctx do
    {:ok, _subscription, _history} = AgentRuns.subscribe(ctx.run.id, scope: ctx.scope)
    moved = Enum.map(1..2, &say(ctx.scope, ctx.run, "moved #{&1}"))
    live = Enum.map(moved, fn _event -> live_copy() end)

    follow(ctx)
    assert_receive {:fed, _caught_up}

    Enum.each(live, &send(ctx.view.pid, &1))
    render(ctx.view)
    refute_receive {:fed, _}

    next = say(ctx.scope, ctx.run, "after the follow")
    assert_receive {:fed, [seq]}
    assert seq == next.seq
  end

  @tag scenario: "web-shell/FR-412/S3"
  test "nothing written since the read hands nothing over", ctx do
    follow(ctx)

    refute_receive {:fed, _}
  end

  defp live_copy do
    assert_receive {:run_event, _data} = message
    message
  end

  defp follow(ctx) do
    send(ctx.view.pid, {:follow, ctx.run_view, ctx.history})
    render(ctx.view)
  end

  defp say(scope, run, text) do
    {:ok, event} =
      Lagrange.Engine.emit_run_event(
        %{run_id: run.id, kind: :model_output, payload: %{"text" => text}},
        scope: scope
      )

    event
  end
end
