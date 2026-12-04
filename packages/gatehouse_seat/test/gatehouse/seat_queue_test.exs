defmodule Gatehouse.SeatQueueTest do
  # protects: gates/FR-057, every waiting run waits in one queue in arrival order
  use ExUnit.Case, async: true

  import Gatehouse.SeatCase

  alias Gatehouse.Seat

  @packages Path.expand("../../..", __DIR__)
  @gate_slot "gatehouse/priv/mix/gate_slot.exs"

  defp gate(opts, worktree),
    do: Seat.request("precommit", :gate, Keyword.put(opts, :worktree, worktree))

  defp full(opts) do
    for index <- 1..4 do
      {:ok, holder} = Seat.take(gate(opts, "/holder-#{index}"), opts)
      holder
    end
  end

  @tag scenario: "gates/FR-057/S1"
  test "gates/FR-057/S1 two freed shares go to the first two waiters in arrival order" do
    opts = seat(cpus: 8, memory_gb: 64)
    [first_held, second_held | rest] = full(opts)
    [a, b, c] = for name <- ~w(/a /b /c), do: gate(opts, name)
    for waiter <- [a, b, c], do: assert({:wait, _} = Seat.ask(waiter, opts))

    Seat.release(first_held)
    assert {:wait, %{behind: %{"run" => run}}} = Seat.ask(c, opts)
    assert run == a.run
    assert {:wait, _} = Seat.ask(b, opts)
    assert {:ok, a_share} = Seat.ask(a, opts)

    Seat.release(second_held)
    assert {:wait, %{behind: %{"run" => run}}} = Seat.ask(c, opts)
    assert run == b.run
    assert {:ok, b_share} = Seat.ask(b, opts)

    Enum.each([a_share, b_share | rest], &Seat.release/1)
  end

  @tag scenario: "gates/FR-057/S2"
  test "gates/FR-057/S2 a big waiter past the starvation age holds back a small one that fits" do
    opts = seat(cpus: 8, memory_gb: 64, starve_after_s: 0)
    {:ok, one} = Seat.take(gate(opts, "/one"), opts)
    {:ok, two} = Seat.take(gate(opts, "/two"), opts)

    big = Seat.request("prepush", :heavy, Keyword.put(opts, :worktree, "/big"))
    assert {:wait, %{short: [:cpu]}} = Seat.ask(big, opts)

    small = gate(opts, "/small")
    assert {:wait, %{behind: %{"run" => run}}} = Seat.ask(small, opts)
    assert run == big.run

    Seat.release(one)
    assert {:wait, _} = Seat.ask(small, opts)
    assert {:ok, big_share} = Seat.ask(big, opts)

    Seat.release(big_share)
    Seat.release(two)
  end

  @tag scenario: "gates/FR-057/S3"
  test "gates/FR-057/S3 a killed waiter leaves the queue and the next one is admitted" do
    opts = seat(cpus: 8, memory_gb: 64)
    [freed | rest] = full(opts)
    waiting = opts |> Keyword.drop([:out]) |> Keyword.put(:worktree, "/a")

    a =
      os_process("""
      opts = #{inspect(waiting)}
      request = Gatehouse.Seat.request("precommit", :gate, opts)
      Gatehouse.Seat.take(request, Keyword.put(opts, :out, &IO.puts/1))
      """)

    await_line(a, "waits")
    b = gate(opts, "/b")
    assert {:wait, _} = Seat.ask(b, opts)

    System.cmd("kill", ["-9", to_string(a.pid)])
    await_exit(a)
    Seat.release(freed)

    assert {:ok, share} = Seat.ask(b, opts)
    Enum.each([share | rest], &Seat.release/1)
  end

  test "a waiter for another scope is listed and ordered in its scope, and the seat passes over it" do
    opts = seat(cpus: 8, memory_gb: 64)
    outside = Seat.request("prepush", :heavy, Keyword.put(opts, :worktree, "/outside"))
    :ok = Seat.Records.join(outside, "heavy-run ports 1", opts)
    later = Seat.request("prepush", :heavy, Keyword.put(opts, :worktree, "/later"))
    :ok = Seat.Records.join(later, "heavy-run ports 2", opts)

    assert Seat.Records.first?(later, opts)
    assert Seat.status(opts) |> Enum.join("\n") =~ "waits for heavy-run ports 1"
    assert {:ok, share} = Seat.ask(gate(opts, "/outside"), opts)

    Seat.release(share)
    Enum.each([outside, later], &Seat.Records.leave(&1, opts))
  end

  test "one wait list: no package defines a second Arrival module" do
    sources = Path.wildcard(Path.join(@packages, "*/{lib,priv}/**/*.{ex,exs}"))

    # Task 5.1 deletes GateSlot.Arrival with gate_slot.exs, and this exemption with it.
    found =
      for path <- sources,
          Path.relative_to(path, @packages) != @gate_slot,
          File.read!(path) =~ ~r/^\s*defmodule [\w.]*Arrival do/m,
          do: Path.relative_to(path, @packages)

    assert found == []
  end
end
