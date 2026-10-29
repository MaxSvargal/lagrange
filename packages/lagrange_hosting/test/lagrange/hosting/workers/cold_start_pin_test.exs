defmodule Lagrange.Hosting.Workers.ColdStartPinTest do
  @moduledoc """
  A pinned cold start runs only on the node that queued it, within its window
  (`sandbox/FR-296`).
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Hosting.Workers.ColdStartWorker

  @environment_id "01a17802-33c9-7feb-af10-c95d30378f9b"

  @tag subject: "Lagrange.Hosting.Workers.ColdStartWorker/pinned-start-snoozes-elsewhere"
  test "a start pinned to another node snoozes there" do
    assert {:snooze, 5} = ColdStartWorker.perform(job("axonn_a@127.0.0.1", DateTime.utc_now()))
  end

  @tag subject: "Lagrange.Hosting.Workers.ColdStartWorker/pinned-start-runs-after-window"
  test "a start pinned to a node gone past its window runs anywhere" do
    stale = DateTime.add(DateTime.utc_now(), -120, :second)

    refute match?({:snooze, _}, ColdStartWorker.perform(job("axonn_a@127.0.0.1", stale)))
  end

  @tag subject: "Lagrange.Hosting.Workers.ColdStartWorker/pinned-start-runs-on-its-node"
  test "a start pinned to this node runs" do
    refute match?(
             {:snooze, _},
             ColdStartWorker.perform(job(to_string(node()), DateTime.utc_now()))
           )
  end

  defp job(node, inserted_at) do
    %Oban.Job{
      args: %{"environment_id" => @environment_id, "node" => node},
      inserted_at: inserted_at,
      attempt: 1,
      max_attempts: 1,
      priority: 3
    }
  end
end
