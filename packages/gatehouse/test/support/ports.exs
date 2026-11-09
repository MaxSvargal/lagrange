defmodule Gatehouse.Ports do
  @moduledoc "A block of free loopback ports below the OS ephemeral range, where no neighbouring socket takes the next one."

  @low 10_000
  @span 20_000

  def free_block(count) do
    first = @low + :rand.uniform(@span)
    taken = for port <- first..(first + count - 1), do: :gen_tcp.listen(port, ip: {127, 0, 0, 1})
    for {:ok, socket} <- taken, do: :gen_tcp.close(socket)
    if Enum.all?(taken, &match?({:ok, _}, &1)), do: first, else: free_block(count)
  end
end
