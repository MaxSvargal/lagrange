defmodule Lagrange.Storage.Backend.Runner do
  @moduledoc """
  A program with a live input channel, run where a workspace lives
  (`sandbox/FR-1560`): the child's stdin is a FIFO under the working
  directory that its launch shell opens and unlinks, written by a process
  this module owns, so the child reads EOF only on `:close`.

  The runner sends its owner `{runner, {:data, chunk}}` for each chunk of
  output (stderr included) and `{runner, {:exit_status, status}}` once; it
  accepts `{:write, iodata}`, `:close` (the child's EOF) and `:terminate`
  (TERM, then KILL after the grace). The owner's death kills the child.
  """
  @moduledoc tier: :internal

  @grace_ms 5_000
  @release ~S(exec 3<>"$1"; rm -f "$1")
  @detach ~S(exec <"$1"; rm -f -- "$1"; shift; exec "$@")

  @doc "Starts `program` with `args` in `dir`, the environment `env` merged over (or, with `clean?`, replacing) this host's."
  @spec start(String.t(), [String.t()], keyword(), pid()) :: {:ok, pid()} | {:error, term()}
  def start(program, args, opts, owner) do
    parent = self()
    runner = spawn(fn -> init(parent, program, args, opts, owner) end)

    receive do
      {^runner, :started} -> {:ok, runner}
      {^runner, {:refused, reason}} -> {:error, reason}
    after
      10_000 ->
        Process.exit(runner, :kill)
        {:error, :start_timeout}
    end
  end

  defp init(parent, program, args, opts, owner) do
    Process.flag(:trap_exit, true)
    ref = Process.monitor(owner)
    dir = Keyword.fetch!(opts, :dir)
    fifo = Path.join(dir, ".input-#{System.unique_integer([:positive])}")

    case System.cmd("mkfifo", ["-m", "600", fifo], stderr_to_stdout: true) do
      {_out, 0} ->
        port =
          Port.open({:spawn_executable, "/bin/sh"}, [
            :binary,
            :exit_status,
            :stderr_to_stdout,
            :hide,
            args: ["-c", @detach, "sh", fifo, program | args],
            cd: dir,
            env: port_env(Keyword.get(opts, :env, []), Keyword.get(opts, :clean_env, false))
          ])

        send(parent, {self(), :started})
        writer = spawn_link(fn -> write_loop(fifo) end)
        loop(%{port: port, writer: writer, fifo: fifo, owner: owner, ref: ref, killing: false})

      {out, status} ->
        send(parent, {self(), {:refused, {:mkfifo, status, String.trim(out)}}})
    end
  end

  defp loop(state) do
    %{port: port, writer: writer} = state

    receive do
      {^port, {:data, chunk}} ->
        send(state.owner, {self(), {:data, chunk}})
        loop(state)

      {^port, {:exit_status, status}} ->
        finish(state, status)

      {:write, data} ->
        send(writer, {:write, data})
        loop(state)

      :close ->
        send(writer, :close)
        loop(state)

      :terminate ->
        terminate(state)

      :kill ->
        kill(state, "-KILL")
        loop(state)

      {:DOWN, ref, :process, _owner, _reason} when ref == state.ref ->
        kill(state, "-KILL")
        finish(state, nil)

      {:EXIT, _pid, _reason} ->
        loop(state)
    end
  end

  defp terminate(%{killing: true} = state), do: loop(state)

  defp terminate(state) do
    kill(state, "-TERM")
    Process.send_after(self(), :kill, @grace_ms)
    loop(%{state | killing: true})
  end

  defp finish(state, status) do
    Process.exit(state.writer, :kill)
    release(state.fifo)
    if status, do: send(state.owner, {self(), {:exit_status, status}})
  end

  defp kill(%{port: port}, signal) do
    with {:os_pid, pid} <- Port.info(port, :os_pid) do
      System.cmd("kill", [signal, to_string(pid)], stderr_to_stdout: true)
    end

    :ok
  rescue
    _ -> :ok
  end

  defp write_loop(fifo) do
    case :file.open(String.to_charlist(fifo), [:write, :raw, :binary]) do
      {:ok, device} -> write_loop(device, fifo)
      {:error, _reason} -> :ok
    end
  end

  defp write_loop(device, fifo) do
    receive do
      {:write, data} ->
        _ = :file.write(device, data)
        write_loop(device, fifo)

      :close ->
        :file.close(device)
    end
  end

  # A launch shell that never opened the FIFO leaves the writer blocked in
  # `open`; holding the FIFO read-write frees it and the unlink removes it.
  defp release(fifo) do
    if File.exists?(fifo) do
      System.cmd("/bin/sh", ["-c", @release, "sh", fifo], stderr_to_stdout: true)
      File.rm(fifo)
    end

    :ok
  end

  defp port_env(env, clean?) do
    named = for {name, value} <- env, value != nil, into: MapSet.new(), do: name

    cleared =
      if clean?,
        do: for({name, _} <- System.get_env(), name not in named, do: {name, nil}),
        else: []

    for {name, value} <- cleared ++ env do
      if value == nil,
        do: {String.to_charlist(name), false},
        else: {String.to_charlist(name), String.to_charlist(value)}
    end
  end
end
