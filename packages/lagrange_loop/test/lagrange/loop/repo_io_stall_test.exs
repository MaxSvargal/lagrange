defmodule Lagrange.Loop.RepoIoStallTest do
  # protects: a loop run's store pool, started as the mix task starts it, rides out a 30 s IO stall of its
  # connections: a query queued behind a stalled one waits and answers, and the stalled query answers too, where
  # DBConnection's default bounds drop the queued one (the Lease.renew "queued" errors of lghostio-1220).
  use Lagrange.Loop.Case, async: true

  alias Ecto.Adapters.SQL

  @stall_s 30

  defp start_run_repo(bounds) do
    {repo, options} = Mix.Tasks.Lagrange.Loop.repo_child(["run", "ride-out"], loop: "0a1b2c3d")
    options = bounds ++ [pool_size: 1, name: nil, pool: DBConnection.ConnectionPool] ++ options
    start_supervised!(Supervisor.child_spec({repo, options}, id: make_ref()))
  end

  defp stall_then_queue(pool) do
    stalled = Task.async(fn -> SQL.query(pool, "SELECT pg_sleep($1::int)", [@stall_s]) end)
    Process.sleep(500)
    {waited, queued} = :timer.tc(fn -> SQL.query(pool, "SELECT 1") end, :millisecond)
    {Task.await(stalled, :timer.seconds(@stall_s * 3)), queued, waited}
  end

  @tag timeout: :timer.seconds(@stall_s * 4)
  test "a run's pool answers a query queued behind a 30 s stall, where the default bounds drop it" do
    run = start_run_repo([])
    defaults = start_run_repo(queue_target: 50, queue_interval: 2_000, timeout: 15_000)

    [{stalled, queued, waited}, {_, dropped, _}] =
      [run, defaults]
      |> Enum.map(fn pool -> Task.async(fn -> stall_then_queue(pool) end) end)
      |> Task.await_many(:timer.seconds(@stall_s * 3))

    assert {:ok, _} = stalled
    assert {:ok, %{rows: [[1]]}} = queued
    assert waited >= (@stall_s - 1) * 1_000
    assert {:error, %DBConnection.ConnectionError{}} = dropped
  end
end
