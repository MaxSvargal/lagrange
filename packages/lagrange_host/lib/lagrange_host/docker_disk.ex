defmodule LagrangeHost.DockerDisk do
  @moduledoc """
  One disk-heavy container scenario at a time on this machine's Docker VM
  (`testing/FR-935`). A listening loopback port is the lock: every lane and
  worktree sees it, and the OS frees it when its holder dies.
  """

  @port 47_047
  @retry_ms 1_000

  @doc false
  @spec one_at_a_time((-> result), :inet.port_number()) :: result when result: term()
  def one_at_a_time(fun, port \\ @port) do
    socket = take(port)

    try do
      fun.()
    after
      :gen_tcp.close(socket)
    end
  end

  defp take(port) do
    case :gen_tcp.listen(port, ip: {127, 0, 0, 1}) do
      {:ok, socket} ->
        socket

      {:error, :eaddrinuse} ->
        Process.sleep(@retry_ms)
        take(port)
    end
  end
end
