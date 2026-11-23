defmodule Gatehouse.SeatTest do
  # protects: gates/FR-056, a machine admits every gate run through one seat with a CPU and a memory capacity
  use ExUnit.Case, async: true

  import Gatehouse.SeatCase

  alias Gatehouse.Seat

  @gib 1024 * 1024 * 1024

  defp peaks(opts, rung, bytes) do
    rows = for peak <- bytes, do: JSON.encode!(%{gate: rung, peak: peak}) <> "\n"
    File.write!(Seat.Peak.path(opts), rows)
  end

  defp lines(opts) do
    me = self()
    Keyword.put(opts, :out, &send(me, {:line, &1}))
  end

  @tag scenario: "gates/FR-056/S1"
  test "gates/FR-056/S1 a waiter that fits the CPU but not the memory waits on memory" do
    opts = seat(cpus: 8, memory_gb: 16)
    peaks(opts, "prepush", List.duplicate(div(20 * @gib, 3), 3))
    peaks_add(opts, "precommit", List.duplicate(div(16 * @gib, 3), 3))

    {:ok, holder} =
      Seat.take(Seat.request("prepush", :heavy, Keyword.put(opts, :worktree, "/a")), opts)

    assert holder.share.memory_mb == 10 * 1024

    waiter = Seat.request("precommit", :gate, Keyword.put(opts, :worktree, "/b"))
    assert waiter.cpu <= 8 - holder.share.cpu
    assert {:wait, why} = Seat.ask(waiter, opts)
    assert why.short == [:memory]

    status = Enum.join(Seat.status(opts), "\n")
    assert status =~ ~r/1\. #{waiter.run} .*short: memory/
    refute status =~ "short: cpu"

    Seat.release(holder)
  end

  @tag scenario: "gates/FR-056/S2"
  test "gates/FR-056/S2 two products on one machine take turns on the same seat" do
    opts = seat(cpus: 8, memory_gb: 64)
    a = Seat.request("prepush", :heavy, Keyword.put(opts, :worktree, "/products/a"))
    b = Seat.request("prepush", :heavy, Keyword.put(opts, :worktree, "/products/b"))

    {:ok, holder} = Seat.take(a, lines(opts))
    assert_receive {:line, held}

    told = lines(opts)
    waiting = Task.async(fn -> Seat.take(b, told) end)
    assert_receive {:line, waits}, 5_000
    assert waits =~ "waits"
    assert held =~ Seat.dir(opts) and waits =~ Seat.dir(opts)

    Seat.release(holder)
    assert {:ok, second} = Task.await(waiting, 5_000)
    assert second.request.worktree == "/products/b"
    Seat.release(second)
  end

  @tag scenario: "gates/FR-056/S3"
  test "gates/FR-056/S3 a holder killed with SIGKILL frees its share with no cleanup" do
    opts = seat(cpus: 8, memory_gb: 64)
    held = Keyword.drop(opts, [:out]) |> Keyword.put(:worktree, "/killed")

    holder =
      os_process("""
      opts = #{inspect(held)}
      {:ok, _} = Gatehouse.Seat.take(Gatehouse.Seat.request("prepush", :heavy, opts), opts)
      IO.puts("held")
      receive do: (:never -> :ok)
      """)

    await_line(holder, "held")
    next = Seat.request("prepush", :heavy, Keyword.put(opts, :worktree, "/next"))
    assert {:wait, _why} = Seat.ask(next, opts)

    System.cmd("kill", ["-9", to_string(holder.pid)])
    await_exit(holder)

    assert {:ok, share} = Seat.take(next, opts)
    Seat.release(share)
  end

  @tag scenario: "gates/FR-056/S4"
  test "gates/FR-056/S4 a second run in a worktree with a queued run is refused naming it" do
    opts = seat(cpus: 8, memory_gb: 64)

    {:ok, holder} =
      Seat.take(Seat.request("prepush", :heavy, Keyword.put(opts, :worktree, "/other")), opts)

    first = Seat.request("prepush", :heavy, Keyword.merge(opts, worktree: "/lane", run: "r1"))
    told = lines(opts)
    queued = Task.async(fn -> Seat.take(first, told) end)
    assert_receive {:line, waits}, 5_000
    assert waits =~ "r1"
    assert Enum.any?(Seat.waiters(opts), &(&1["run"] == "r1"))

    second = Seat.request("prepush", :heavy, Keyword.put(opts, :worktree, "/lane"))
    assert {:refused, message} = Seat.ask(second, opts)
    assert message =~ "r1"
    assert message =~ "mix gatehouse.heavy cancel r1"

    Seat.release(holder)
    {:ok, share} = Task.await(queued, 5_000)
    Seat.release(share)
  end

  @tag scenario: "gates/FR-056/S5"
  test "gates/FR-056/S5 an unmeasured rung reserves the default, then the median of three" do
    opts = seat(cpus: 8, memory_gb: 64, default_memory_gb: 6)
    peaks(opts, "prepush", [2 * @gib, 3 * @gib])

    request = Seat.request("prepush", :heavy, Keyword.put(opts, :worktree, "/a"))
    {:ok, holder} = Seat.take(request, opts)
    assert holder.share.memory_mb == 6 * 1024
    assert holder.share.source == :default
    Seat.release(holder, 0)

    [_, _, measured] = Seat.Peak.rows(opts)
    assert measured["run"] == request.run and measured["peak"] < 2 * @gib
    assert Seat.reservation("prepush", opts) == {3 * 1024, :measured}
  end

  defp peaks_add(opts, rung, bytes) do
    rows = for peak <- bytes, do: JSON.encode!(%{gate: rung, peak: peak}) <> "\n"
    File.write!(Seat.Peak.path(opts), rows, [:append])
  end
end
