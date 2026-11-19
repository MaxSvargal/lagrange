defmodule Gatehouse.PortsTest do
  @moduledoc "`testing/FR-1334` S1 and S2: one node's callers of `Gatehouse.Ports.free_block/1` get blocks of their own."
  # protects: two async tests of one node never get the same loopback port to listen on
  use ExUnit.Case, async: true

  alias Gatehouse.Ports

  @tag scenario: "testing/FR-1334/S1"
  test "concurrent callers get disjoint blocks" do
    test = self()

    # Each caller listens on its block's ports before it reports them, so a
    # port is shown free at hand-out and stays held until every caller has
    # reported.
    callers =
      for _ <- 1..50 do
        spawn_link(fn ->
          first = Ports.free_block(3)
          ports = Enum.to_list(first..(first + 2))
          sockets = for port <- ports, do: :gen_tcp.listen(port, ip: {127, 0, 0, 1})
          send(test, {:block, self(), ports, Enum.map(sockets, &elem(&1, 0))})
          receive(do: (:done -> for({:ok, socket} <- sockets, do: :gen_tcp.close(socket))))
        end)
      end

    blocks =
      for caller <- callers do
        assert_receive {:block, ^caller, ports, results}, 5_000
        {ports, results}
      end

    Enum.each(callers, &send(&1, :done))
    ports = Enum.flat_map(blocks, &elem(&1, 0))

    assert length(ports) == 150
    assert length(Enum.uniq(ports)) == 150
    assert Enum.all?(blocks, fn {_, results} -> results == [:ok, :ok, :ok] end)
  end

  @tag scenario: "testing/FR-1334/S2"
  test "a taken port is skipped" do
    {:ok, socket} = :gen_tcp.listen(Ports.next(), ip: {127, 0, 0, 1})
    {:ok, taken} = :inet.port(socket)

    first = Ports.free_block(3)
    :gen_tcp.close(socket)

    refute taken in first..(first + 2)
  end
end
