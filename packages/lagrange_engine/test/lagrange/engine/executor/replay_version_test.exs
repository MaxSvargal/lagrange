defmodule Lagrange.Engine.Executor.ReplayVersionTest do
  @moduledoc "`engine/FR-419/S4`: a replay keys its calls under its imported recordings' version."
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine.Executor
  alias Lagrange.Engine.Executor.Codec.Term
  alias Lagrange.Engine.Executor.Recording
  alias Lagrange.Engine.Executor.Request
  alias Lagrange.Engine.Key
  alias Lagrange.Engine.Reuse
  alias Lagrange.Engine.Test.Generators
  alias Lagrange.Engine.Test.RecordedRuns

  defp request(run, version) do
    %Request{
      executor_id: :version_probe,
      version: version,
      operation: :render,
      inputs: [prompt: "render the recorded"],
      stage_id: Ash.UUID.generate(),
      run_id: run.id,
      tenant_id: run.tenant_id,
      input_key: "input",
      mode: :replay
    }
  end

  defp import!(run, request) do
    {:ok, [line]} = Term.encode(:recorded)

    {:ok, _recording} =
      Recording.import(run, %{
        "header" => %{
          "key" => Request.key(%{request | ordinal: 1}).digest,
          "executor" => to_string(request.executor_id),
          "version" => request.version,
          "operation" => to_string(request.operation)
        },
        "lines" => [line],
        "effects" => %{"workspace_patch" => "", "artifact_keys" => []}
      })
  end

  @tag subject: "Lagrange.Engine.Executor.dispatch/4/replays-under-recorded-version"
  test "a recording imported for the run replays on a host whose harness differs" do
    run = RecordedRuns.run(RecordedRuns.house_scope(), :record)
    recorded = request(run, "cli:recorded-host")
    import!(run, recorded)

    {result, call} =
      Executor.dispatch(%{recorded | version: "cli:this-host"}, fn -> flunk("called") end, Term)

    assert result == :recorded
    assert call.origin == :replayed
  end

  @tag subject: "Lagrange.Engine.Reuse.stage_key/3/replays-under-recorded-version"
  test "a replay run's stage key names its imported recordings' version" do
    scope = RecordedRuns.house_scope()
    tenant_id = Lagrange.Scope.tenant_id(scope)
    project = Generators.project(owner_ref: tenant_id)
    thread = Lagrange.Engine.open_thread!(tenant_id, project.id, %{title: "v"}, scope: scope)

    run =
      Lagrange.Engine.admit_run!(
        %{
          tenant_id: tenant_id,
          thread_id: thread.id,
          project_id: project.id,
          pipeline: :reuse_probe,
          route: :reuse_probe,
          instruction: "render the recorded",
          executor_mode: :replay,
          origin: :replay
        },
        scope: scope
      )

    stage = %{role: :render, input: %{}}
    host = Reuse.stage_key(run, stage)

    {:ok, _recording} =
      Recording.import(run, %{
        "header" => %{
          "key" => "k1:recorded",
          "executor" => to_string(host.components.executor),
          "version" => "cli:recorded-host"
        },
        "lines" => [],
        "effects" => %{"workspace_patch" => "", "artifact_keys" => []}
      })

    replayed = Reuse.stage_key(run, stage)

    assert Key.diff(host, replayed) == [:version]
    assert replayed.components.version == "cli:recorded-host"
  end
end
