defmodule Gatehouse.CappedTest do
  @moduledoc "A capped run's peak sample (`verification/FR-905`) never holds up the run's answer."
  use ExUnit.Case, async: true
  # guards: a sample walks every process of the node; on a loaded node a walk takes
  # seconds, and a run that waited on one made each gate step wait on the whole node

  alias Gatehouse.Capped

  @cap 64 * 1024 * 1024

  defp start(held) do
    test = self()

    fun = fn ->
      send(test, {:running, self()})
      receive(do: (:go -> :done))
    end

    task = Task.async(fn -> Capped.run(fun, @cap, sample: true, held: held) end)
    assert_receive {:running, pid}, 2_000
    {task, pid}
  end

  test "a run ends at once while its sample is still walking the node" do
    test = self()

    {task, pid} =
      start(fn _leader ->
        send(test, :walking)
        receive(do: (:never -> 0))
      end)

    assert_receive :walking, 2_000
    send(pid, :go)

    assert {:ok, {:ok, :done, 0}} = Task.yield(task, 2_000)
  end

  test "a sample taken while the run lasts is its peak" do
    test = self()

    {task, pid} =
      start(fn _leader ->
        send(test, :sampled)
        4096
      end)

    assert_receive :sampled, 2_000
    assert_receive :sampled, 2_000
    send(pid, :go)

    assert {:ok, {:ok, :done, 4096}} = Task.yield(task, 2_000)
  end
end
