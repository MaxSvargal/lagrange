defmodule LagrangeWeb.Shell.Live.TranscriptPaneTest do
  @moduledoc """
  `TranscriptPane.track/2` and `retrack/1` read the conversation off the
  view's process and draw it on the view when the read lands, without losing
  an event written while the read was in flight.
  """
  use Lagrange.Platform.DataCase, async: false

  import LagrangeTestKit.Queries, only: [trace_queries: 2]
  import Phoenix.LiveViewTest

  alias Lagrange.Engine.Test.Generators
  alias LagrangeWeb.Shell.Test.TranscriptLive

  @endpoint LagrangeWebKit.TestEndpoint

  setup do
    {_tenant, scope} = Generators.Tenancy.tenant_with_scope()
    project = Generators.project(scope: scope)
    %{scope: scope, project: project}
  end

  defp conversation(%{scope: scope, project: project}, said) do
    thread = Generators.thread(scope: scope, project: project)
    run = Generators.run(scope: scope, thread: thread, instruction: "build it")
    say(scope, run, said)
    {thread, run}
  end

  defp say(scope, run, text) do
    {:ok, _} =
      Lagrange.Engine.emit_run_event(
        %{run_id: run.id, kind: :model_output, payload: %{"text" => text}},
        scope: scope
      )
  end

  defp mounted(scope, session \\ %{}) do
    {:ok, view, _html} =
      live_isolated(Phoenix.ConnTest.build_conn(), TranscriptLive,
        session: Map.put(session, "scope", scope)
      )

    view
  end

  test "the conversation is read off the view's process and drawn", ctx do
    {thread, _run} = conversation(ctx, "The first draft is ready.")
    view = mounted(ctx.scope)

    {html, queries} =
      trace_queries(
        fn ->
          render_hook(view, "track", %{"thread" => thread.id})
          render_async(view)
        end,
        from: :any
      )

    assert html =~ "The first draft is ready."

    {on_view, off_view} = Enum.split_with(queries, &(&1.pid == view.pid))

    assert MapSet.subset?(
             MapSet.new([
               "engine_threads",
               "engine_runs",
               "engine_run_events",
               "engine_messages"
             ]),
             MapSet.new(off_view, & &1.source)
           )

    assert Enum.map(on_view, & &1.source) == ["engine_runs", "engine_run_events"],
           "the view reads only the run's row and the events past the read"
  end

  test "an event written after the read and before the subscribe is drawn", ctx do
    {thread, run} = conversation(ctx, "The first draft is ready.")
    view = mounted(ctx.scope, %{"hold" => self()})

    render_hook(view, "track", %{"thread" => thread.id})
    assert_receive {:held, pid}, 5_000
    say(ctx.scope, run, "Written while the read was in flight.")
    send(pid, :go)

    html = render_async(view)
    assert html =~ "The first draft is ready."
    assert html =~ "Written while the read was in flight."
  end

  test "a newer track supersedes a read still in flight", ctx do
    {first, _run} = conversation(ctx, "Said in the first conversation.")
    {second, _run} = conversation(ctx, "Said in the second conversation.")
    gate_reads()
    view = mounted(ctx.scope)

    render_hook(view, "track", %{"thread" => first.id})
    superseded = reading(first.id)
    render_hook(view, "track", %{"thread" => second.id})
    send(reading(second.id), :read)

    html = render_async(view)
    assert html =~ "Said in the second conversation."
    refute html =~ "Said in the first conversation."
    refute Process.alive?(superseded)
  end

  test "a transcript still being read does not say it is empty", ctx do
    {thread, _run} = conversation(ctx, "The first draft is ready.")
    view = mounted(ctx.scope, %{"hold" => self()})

    html = render_hook(view, "track", %{"thread" => thread.id})
    refute html =~ "Nothing from the agent yet."

    go()
    assert render_async(view) =~ "The first draft is ready."
  end

  test "a retrack keeps drawing what the earlier run said", ctx do
    {thread, run} = conversation(ctx, "The first draft is ready.")
    view = mounted(ctx.scope)
    render_hook(view, "track", %{"thread" => thread.id})
    assert render_async(view) =~ "The first draft is ready."

    Ash.Seed.update!(run, %{state: :completed})
    next = Generators.run(scope: ctx.scope, thread: thread, instruction: "again")
    render_hook(view, "retrack", %{})
    say(ctx.scope, next, "The second draft is ready.")

    html = render_async(view)
    assert html =~ "The first draft is ready."
    assert html =~ "The second draft is ready."
  end

  test "a switch never shows zero turns between the old conversation and the new one", ctx do
    {first, _run} = conversation(ctx, "Said in the first conversation.")
    {second, _run} = conversation(ctx, "Said in the second conversation.")
    view = mounted(ctx.scope, %{"hold" => self()})
    render_hook(view, "track", %{"thread" => first.id})
    go()
    assert render_async(view) =~ "Said in the first conversation."

    render_hook(view, "track", %{"thread" => second.id})

    assert has_element?(view, "#studio-transcript-turns > *") or
             has_element?(view, "#studio-transcript[aria-busy=true]"),
           "a transcript drawn with no turns says it is still being read"

    go()
    assert render_async(view) =~ "Said in the second conversation."
    refute has_element?(view, "#studio-transcript[aria-busy]")
  end

  test "a retrack reads the latest run off the view's process", ctx do
    {thread, run} = conversation(ctx, "The first draft is ready.")
    view = mounted(ctx.scope)
    render_hook(view, "track", %{"thread" => thread.id})
    assert render_async(view) =~ "The first draft is ready."

    Ash.Seed.update!(run, %{state: :completed})
    next = Generators.run(scope: ctx.scope, thread: thread, instruction: "again")
    say(ctx.scope, next, "The second draft is ready.")

    {html, queries} =
      trace_queries(
        fn ->
          render_hook(view, "retrack", %{})
          render_async(view)
        end,
        from: :any
      )

    assert html =~ "The first draft is ready."
    assert html =~ "The second draft is ready."

    {on_view, off_view} = Enum.split_with(queries, &(&1.pid == view.pid))

    assert MapSet.subset?(
             MapSet.new(["engine_runs", "engine_run_events", "engine_messages"]),
             MapSet.new(off_view, & &1.source)
           )

    assert Enum.map(on_view, & &1.source) == ["engine_runs", "engine_run_events"],
           "the view reads only the run's row and the events past the read"
  end

  test "a newer track supersedes a retrack's read still in flight", ctx do
    {first, run} = conversation(ctx, "Said in the first conversation.")
    {second, _run} = conversation(ctx, "Said in the second conversation.")
    view = mounted(ctx.scope)
    render_hook(view, "track", %{"thread" => first.id})
    render_async(view)

    Ash.Seed.update!(run, %{state: :completed})
    next = Generators.run(scope: ctx.scope, thread: first, instruction: "again")
    say(ctx.scope, next, "Said in the first conversation's next run.")

    gate_reads()
    render_hook(view, "retrack", %{})
    superseded = reading(first.id)
    render_hook(view, "track", %{"thread" => second.id})
    send(reading(second.id), :read)

    html = render_async(view)
    assert html =~ "Said in the second conversation."
    refute html =~ "Said in the first conversation"
    refute Process.alive?(superseded)
  end

  defp gate_reads do
    LagrangeTestKit.Config.with_config(:lagrange_web_kit, %{
      LagrangeWeb.Shell => [transcript_host: LagrangeWeb.Shell.Test.GatedHost],
      LagrangeWeb.Shell.Test.GatedHost => self()
    })
  end

  defp reading(thread_id) do
    assert_receive {:reading, reader, ^thread_id}, 5_000
    reader
  end

  defp go do
    assert_receive {:held, pid}, 5_000
    send(pid, :go)
  end
end
