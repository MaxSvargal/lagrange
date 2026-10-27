defmodule Lagrange.Engine.StageRunnerBootTest do
  @moduledoc """
  The node's stage cap is set at boot (`agents/FR-243`):
  `Lagrange.Engine.StageSupervisor`'s
  child spec carries `max_children: concurrency`, and a cap that is not a
  positive integer refuses to boot.
  """
  # Sync: named_process -- swaps the node-wide stage supervisor for a capped one, killing every running stage.
  use ExUnit.Case, async: false

  alias Lagrange.Engine.StageRunner

  for bad <- [0, -1, nil, 2.5, "10"] do
    @tag subject: "Lagrange.Engine.StageRunner.child_spec/1#refuses/#{inspect(bad)}"
    test "concurrency: #{inspect(bad)} refuses to boot" do
      assert_raise ArgumentError, ~r/concurrency/, fn ->
        StageRunner.child_spec(concurrency: unquote(bad))
      end
    end
  end

  @tag subject: "Lagrange.Engine.StageRunner.child_spec/1#max_children"
  test "a positive cap becomes the supervisor's max_children" do
    %{id: Lagrange.Engine.StageSupervisor, start: {Task.Supervisor, :start_link, [opts]}} =
      StageRunner.child_spec(concurrency: 3)

    assert opts[:max_children] == 3
    assert opts[:name] == Lagrange.Engine.StageSupervisor
  end

  @tag subject: "Lagrange.Engine.StageRunner.start/1#at_capacity"
  test "the running supervisor is capped at its concurrency" do
    cap = 2
    :ok = Supervisor.terminate_child(Lagrange.Engine.Supervisor, StageRunner)
    on_exit(fn -> Supervisor.restart_child(Lagrange.Engine.Supervisor, StageRunner) end)
    start_supervised!(StageRunner.child_spec(concurrency: cap))
    parent = self()

    started =
      for _ <- 1..(cap + 1) do
        StageRunner.start(fn ->
          send(parent, :up)

          receive do
            :stop -> :ok
          end
        end)
      end

    assert [{:ok, _}, {:ok, _}, {:error, :at_capacity}] = started
  end

  @tag subject: "Lagrange.Engine.StageRunner.holder/0"
  test "the holder names this node and stays the same for the whole boot" do
    holder = StageRunner.holder()
    assert String.starts_with?(holder, "#{node()}/")
    assert StageRunner.holder() == holder
  end
end
