defmodule Lagrange.Engine.Executor.ReplayVersionTest do
  @moduledoc "`engine/FR-419/S4`: a replay keys its calls under its imported recordings' version."
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine.Executor
  alias Lagrange.Engine.Executor.Codec.Term
  alias Lagrange.Engine.Executor.Recording
  alias Lagrange.Engine.Executor.Request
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
end
