defmodule Mix.Tasks.Lagrange.Engine.Run.TraceTest do
  @moduledoc """
  `engine/FR-598`: the trace prints a run and its events in insertion order,
  and starts the run resource's repo and nothing else.
  """
  # protects: engine/FR-598
  use Lagrange.Engine.Test.DataCase, async: true

  import ExUnit.CaptureIO

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators
  alias Mix.Tasks.Lagrange.Engine.Run.Trace

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.project(owner_ref: tenant.id, name: "run-trace")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "trace"}, scope: scope)
    {:ok, run: Generators.run(scope: scope, thread: thread, route: :echo)}
  end

  @tag scenario: "engine/FR-598/S1"
  @tag subject: "engine/FR-598/S1/a-run-s-events-in-order"
  test "the run's state and its events print in insertion order with their payloads", ctx do
    for {kind, text} <- [plan: "first", model_output: "second", tool_call: "third"],
        do:
          Engine.emit_run_event!(
            %{
              run_id: ctx.run.id,
              kind: kind,
              payload: %{
                "summary" => text,
                "text" => text,
                "tool_use_id" => "call-1",
                "name" => "read",
                "status" => "invoked"
              }
            },
            scope: ctx.scope
          )

    output = capture_io(fn -> Trace.run([ctx.run.id]) end)

    assert output =~ ~r/^  state\s+#{ctx.run.state}$/m

    positions =
      for text <- ~w(first second third) do
        assert [{at, _}] = Regex.run(~r/\] \w+  .*summary=#{text}/, output, return: :index)
        at
      end

    assert positions == Enum.sort(positions)
    assert output =~ ~s("summary" => "third")
  end

  @tag scenario: "engine/FR-598/S2"
  @tag subject: "engine/FR-598/S2/the-repo-alone-starts"
  test "a parked run's due job stays available and the run parked", ctx do
    parked = Engine.park_run!(ctx.run, %{}, scope: ctx.scope)

    job =
      %{"run_id" => parked.id}
      |> Lagrange.Engine.Workers.StageWorker.new()
      |> Oban.insert!()

    assert job.state == "available"

    _output = capture_io(fn -> Trace.run([parked.id]) end)

    assert Repo.reload!(job).state == "available"
    assert Engine.get_run!(parked.id, scope: ctx.scope).state == parked.state

    assert {repo, started} = on_a_fresh_node("Mix.Tasks.Lagrange.Engine.Run.Trace.start_repo()")
    assert repo == AshPostgres.DataLayer.Info.repo(Lagrange.Engine.Run, :read)
    refute :lagrange_engine in started
    refute :oban in started
  end

  # The task's start on a node that has the test node's code and configuration
  # but runs nothing, so what it starts is all that runs there.
  defp on_a_fresh_node(start) do
    {:ok, peer, _node} = :peer.start(%{connection: 0})

    try do
      on(peer, start)
    after
      :peer.stop(peer)
    end
  end

  defp on(peer, start) do
    :ok = :peer.call(peer, :code, :add_paths, [:code.get_path()], :infinity)

    repo = AshPostgres.DataLayer.Info.repo(Lagrange.Engine.Run, :read)

    config =
      for app <-
            Enum.uniq([
              repo.config()[:otp_app],
              :lagrange_kernel,
              :lagrange_resource,
              :lagrange_engine
            ]),
          do: {app, Application.get_all_env(app)}

    :ok = :peer.call(peer, Application, :put_all_env, [config, [persistent: true]], :infinity)

    {:ok, _} = :peer.call(peer, Application, :ensure_all_started, [:elixir], :infinity)

    {result, _binding} =
      :peer.call(
        peer,
        Code,
        :eval_string,
        ["{#{start}, Enum.map(Application.started_applications(), &elem(&1, 0))}"],
        :infinity
      )

    result
  end
end
