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
  def os_process(body, env \\ []),
    do: spawn_os("elixir", ["-pa", ebin(), "-e", body], File.cwd!(), env)

  @doc """
  `mix args` run in `dir` with a clean gate environment: no inherited
  deps path, Mix env or seat marker. An env value of `false` unsets it.
  """
  def mix_process(dir, args, env \\ []) do
    clean =
      for name <- ~w(MIX_DEPS_PATH MIX_BUILD_PATH MIX_EXS MIX_LOCKFILE GATEHOUSE_SEAT_HELD
                     GATEHOUSE_GATE_SLOT GATEHOUSE_HEAVY_RUN),
          do: {name, false}

    spawn_os("mix", args, dir, clean ++ [{"MIX_ENV", "dev"} | env])
  end

  defp spawn_os(executable, args, dir, env) do
    port =
      Port.open({:spawn_executable, System.find_executable(executable)}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 4096},
        {:cd, dir},
        {:args, args},
        {:env, for({k, v} <- env, do: {String.to_charlist(k), v && String.to_charlist(v)})}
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

  def await_exit(proc, timeout \\ 60_000), do: proc |> await_output(timeout) |> elem(0)

  @doc "The exit status and the lines printed until the exit."
  def await_output(%{port: port} = proc, timeout \\ 120_000, lines \\ []) do
    receive do
      {^port, {:data, {_, line}}} -> await_output(proc, timeout, [line | lines])
      {^port, {:exit_status, status}} -> {status, lines |> Enum.reverse() |> Enum.join("\n")}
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
