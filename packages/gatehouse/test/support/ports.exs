defmodule Gatehouse.Ports do
  @moduledoc """
  A block of free loopback ports below the OS ephemeral range, where no
  neighbouring socket takes the next one (`testing/FR-1334`). One counter per
  node hands out the blocks, so two callers of one node never share a port;
  the counter starts at a random offset, so the nodes of one machine keep to
  different stretches, and a port another process listens on is skipped.
  """

  @low 10_000
  @span 20_000
  @counter {__MODULE__, :counter}
  @below 110
  @above 40

  def free_block(count) when count in 1..@span do
    first = claim(count)
    taken = for port <- first..(first + count - 1), do: :gen_tcp.listen(port, ip: {127, 0, 0, 1})
    for {:ok, socket} <- taken, do: :gen_tcp.close(socket)
    if Enum.all?(taken, &match?({:ok, _}, &1)), do: first, else: free_block(count)
  end

  @doc """
  A `GATEHOUSE_HEAVY_PORT` whose every derived port lies in one block of its
  own: the queue lock, the gate slots and their light slots below it (down
  to 102 under), and the seats, turns and machine slots above it.
  """
  def heavy_port, do: free_block(@below + @above) + @below

  @doc "The first port of the block the next caller would get, if it is free."
  def next, do: start(:atomics.get(counter(), 1))

  # One add hands out the block, so no two callers read the same offset. A
  # block that would run past the span starts over at the bottom.
  defp claim(count) do
    offset = :atomics.add_get(counter(), 1, count) - count
    if rem(offset, @span) + count > @span, do: claim(count), else: start(offset)
  end

  defp start(offset), do: @low + rem(offset, @span)

  defp counter do
    case :persistent_term.get(@counter, nil) do
      nil ->
        :global.trans({@counter, self()}, fn ->
          with nil <- :persistent_term.get(@counter, nil) do
            ref = :atomics.new(1, signed: false)
            :atomics.put(ref, 1, :rand.uniform(@span) - 1)
            :persistent_term.put(@counter, ref)
            ref
          end
        end)

      ref ->
        ref
    end
  end
end
