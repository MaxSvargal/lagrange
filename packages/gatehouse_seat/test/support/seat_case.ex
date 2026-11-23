defmodule Gatehouse.SeatCase do
  @moduledoc """
  A seat of a test's own: a state directory under the package's `tmp`, named
  for this OS process and removed when the test ends, and a block of free
  loopback ports no other test of this node takes.
  """

  import ExUnit.Callbacks, only: [on_exit: 1]

  @low 20_000
  @span 20_000
  @block 16
  @counter {__MODULE__, :counter}

  def seat(extra \\ []) do
    dir = Path.expand("tmp/run-#{System.pid()}/#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf(dir) end)

    Keyword.merge(
      [state: dir, port: ports(), shares: 8, retry_ms: 20, out: fn _ -> :ok end],
      extra
    )
  end

  def ebin, do: Path.join(Mix.Project.app_path(), "ebin")

  @doc "An OS process running `body` with this package on its code path; its output goes to the caller."
  def os_process(body, env \\ []) do
    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 4096},
        {:args, ["-pa", ebin(), "-e", body]},
        {:env, for({k, v} <- env, do: {String.to_charlist(k), String.to_charlist(v)})}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true) end)
    %{port: port, pid: pid}
  end

  def await_line(%{port: port}, pattern, timeout \\ 15_000) do
    receive do
      {^port, {:data, {_, line}}} ->
        if line =~ pattern, do: line, else: await_line(%{port: port}, pattern, timeout)

      {^port, {:exit_status, status}} ->
        raise "the process exited #{status} before printing #{inspect(pattern)}"
    after
      timeout -> raise "no line matching #{inspect(pattern)} in #{timeout} ms"
    end
  end

  def await_exit(%{port: port}, timeout \\ 60_000) do
    receive do
      {^port, {:data, _}} -> await_exit(%{port: port}, timeout)
      {^port, {:exit_status, status}} -> status
    after
      timeout -> raise "no exit in #{timeout} ms"
    end
  end

  defp ports do
    offset = :atomics.add_get(counter(), 1, @block) - @block
    first = @low + rem(offset, @span) + @block

    taken = for port <- (first - @block)..first, do: :gen_tcp.listen(port, ip: {127, 0, 0, 1})
    for {:ok, socket} <- taken, do: :gen_tcp.close(socket)
    if Enum.all?(taken, &match?({:ok, _}, &1)), do: first, else: ports()
  end

  defp counter do
    with nil <- :persistent_term.get(@counter, nil) do
      :global.trans({@counter, self()}, fn ->
        with nil <- :persistent_term.get(@counter, nil) do
          ref = :atomics.new(1, signed: false)
          :atomics.put(ref, 1, :rand.uniform(@span) - 1)
          :persistent_term.put(@counter, ref)
          ref
        end
      end)
    end
  end
end
