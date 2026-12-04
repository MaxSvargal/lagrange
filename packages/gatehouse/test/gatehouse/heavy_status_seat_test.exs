defmodule Gatehouse.HeavyStatusSeatTest do
  use ExUnit.Case, async: true

  # protects: gates/FR-057, every waiting run waits in one queue in arrival order and can see why

  import Gatehouse.HeavyQueueFixture

  alias Gatehouse.Seat

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "gates/FR-057/S4"
  test "gates/FR-057/S4 heavy status prints a waiter's place, share, holder and short dimension",
       %{tmp_dir: dir} do
    context = queue(dir)

    seat = %{
      state: Path.join(dir, "gatehouse"),
      port: Gatehouse.Ports.free_block(16) + 15,
      shares: 8,
      cpus: 8,
      memory_gb: 64
    }

    File.mkdir_p!(Path.join(dir, ".git/gatehouse"))
    File.write!(Path.join(dir, ".git/gatehouse/config.json"), JSON.encode!(%{seat: seat}))
    opts = Map.to_list(seat)

    holder = Seat.request("prepush", :heavy, opts ++ [run: "r1", worktree: "/r1", cpu: 6])
    {:ok, held} = Seat.ask(holder, opts)
    waiter = Seat.request("precommit", :gate, opts ++ [run: "w1", worktree: "/w1", cpu: 4])
    assert {:wait, _} = Seat.ask(waiter, opts)

    {output, 0} = heavy(context, ["status"])

    assert output =~ ~r/^  1\. w1  precommit  needs 4 CPUs 6 GiB  waiting \d+m \d\ds  /m
    assert output =~ ~r/waits on r1 \(\d+m \d\ds\); short: cpu$/m

    Seat.release(held)
  end
end
