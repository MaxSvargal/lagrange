defmodule Gatehouse.Child do
  @moduledoc """
  The one runner of every child command a gate starts (`testing/FR-1397`).

  A child runs under `priv/heavy_guard.pl`, in a process group of its own,
  with its output relayed through the guard: its exit status reaches the
  caller within the guard's grace whatever a process it started still
  holds open, and the group is ended with it. Without `perl` the child runs
  as itself under the same bounds.

  A child that printed nothing and used no CPU for `:hang_ms` (default:
  `heavy_run: [hang_minutes:]` of the root, 30 minutes when unset, no bound
  at 0) ends with exit 124 and the line `hung: printed nothing and used no
  CPU for N minutes: COMMAND in DIR`; one past `:deadline_ms` ends with
  exit 124 and `timed out after N minutes: COMMAND in DIR`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun.Queue
  alias Gatehouse.HeavyRun.Queue.Watch

  @timeout_exit 124
  @guard_grace_ms 20_000
  @kill_grace_ms 10_000

  @type reason :: :timeout | {:hang, non_neg_integer()} | {:stop, term()}

  @type t :: %{
          port: port(),
          pid: String.t() | nil,
          guarded?: boolean(),
          record: Path.t() | nil,
          temp_record: Path.t() | nil,
          command: String.t(),
          dir: Path.t(),
          deadline: integer() | nil,
          deadline_ms: non_neg_integer() | nil,
          stop: reason() | nil,
          watch: Watch.t(),
          kill_ref: reference() | nil,
          timer: reference() | nil,
          on_tick: (-> :ok | {:stop, term()}) | nil,
          on_stop: (reason() -> any()) | nil
        }

  @doc """
  The `systemd-run` arguments that pass on the variables `names` as `get` reads
  them, without those unset or empty: a bare `--setenv NAME` of an unset
  variable sets it empty in the unit.
  """
  @spec setenv([String.t()], (String.t() -> String.t() | nil)) :: [String.t()]
  def setenv(names, get \\ &System.get_env/1),
    do: Enum.flat_map(names, &if(get.(&1) in [nil, ""], do: [], else: ["--setenv", &1]))

  @doc """
  Runs `command` with `args` as `System.cmd/3` does and returns its
  `{output, status}`, stderr merged into the output.

  Options: `:cd`, `:env` (string pairs), `:deadline_ms`, `:hang_ms`,
  `:root` (where `hang_minutes` is read; default the configured root), `:label` (the command as the bound's line names it), `:on_data` (called with each chunk
  as it arrives). A bound's line is appended to the output.
  """
  @spec cmd(String.t(), [String.t()], keyword()) :: {String.t(), non_neg_integer()}
  def cmd(command, args, opts \\ []) do
    {output, status, _info} = command |> open(args, opts) |> collect(opts[:on_data])
    {output, status}
  end

  @doc """
  Starts `command` with `args` and returns the running child for `reduce/3`
  or `collect/2`. Takes the options of `cmd/3` and `:record` (the guard's
  signal record path), `:on_tick` (called each second, `{:stop, reason}`
  ends the child), `:on_stop` (called once with the reason a bound or a
  tick ended it) and `:os_env` (charlist pairs, as `Port.open/2` takes).
  """
  @spec open(String.t(), [String.t()], keyword()) :: t()
  def open(command, args, opts \\ []) do
    path = System.find_executable(command) || raise ErlangError, original: :enoent
    dir = Path.expand(opts[:cd] || File.cwd!())
    perl = System.find_executable("perl")
    guard = guard()
    guarded? = perl != nil and guard != nil
    {record, temp} = record(opts[:record], guarded?)
    {exe, exe_args} = if guarded?, do: {perl, [guard, record, path | args]}, else: {path, args}

    port =
      Port.open({:spawn_executable, exe}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        :hide,
        args: exe_args,
        cd: dir,
        env: env(opts)
      ])

    pid = with {:os_pid, pid} <- Port.info(port, :os_pid), do: Integer.to_string(pid)
    hang_ms = hang_ms(opts)
    now = now_ms()

    %{
      port: port,
      pid: pid,
      guarded?: guarded?,
      record: record,
      temp_record: temp,
      command: opts[:label] || Enum.join([command | args], " "),
      dir: dir,
      deadline: opts[:deadline_ms] && now + opts[:deadline_ms],
      deadline_ms: opts[:deadline_ms],
      stop: nil,
      watch: Watch.new(hang_ms, pid, now),
      kill_ref: nil,
      timer: nil,
      on_tick: opts[:on_tick],
      on_stop: opts[:on_stop]
    }
    |> tick()
  end

  @doc """
  Folds the child's output chunks into `acc` with `fun.(chunk, acc)` until it
  ends and returns `{acc, status, info}`. `info` holds `:ended_by` (`nil` or a
  `t:reason/0`), `:record`, `:command`, `:dir` and `:deadline_ms`.
  """
  @spec reduce(t(), acc, (binary(), acc -> acc)) :: {acc, non_neg_integer(), map()}
        when acc: term()
  def reduce(child, acc, fun), do: loop(child, acc, fun)

  @doc "Like `reduce/3`, collecting the output with the bound's line appended."
  @spec collect(t(), (binary() -> any()) | nil) :: {String.t(), non_neg_integer(), map()}
  def collect(child, on_data \\ nil) do
    {out, status, info} =
      reduce(child, [], fn data, out ->
        if on_data, do: on_data.(data)
        [out | data]
      end)

    out = IO.iodata_to_binary(out)
    out = if line = bound_line(info), do: join(out, line), else: out
    {out, status, info}
  end

  @doc "The line a bound that ended a child leaves, or nil."
  @spec bound_line(map()) :: String.t() | nil
  def bound_line(%{ended_by: {:hang, quiet_ms}} = info),
    do: "hung: #{Queue.quiet(quiet_ms)}: #{info.command} in #{info.dir}"

  def bound_line(%{ended_by: :timeout, deadline_ms: ms} = info),
    do: "timed out after #{minutes(ms)}: #{info.command} in #{info.dir}"

  def bound_line(_info), do: nil

  defp join("", line), do: line <> "\n"

  defp join(out, line),
    do: if(String.ends_with?(out, "\n"), do: out, else: out <> "\n") <> line <> "\n"

  defp minutes(ms) do
    m = ms / 60_000
    if m == trunc(m), do: "#{trunc(m)} minutes", else: "#{Float.round(m, 2)} minutes"
  end

  defp loop(%{port: port} = s, out, fun) do
    receive do
      {^port, {:data, data}} ->
        loop(%{s | watch: Watch.output(s.watch)}, fun.(data, out), fun)

      {^port, {:exit_status, status}} ->
        {out, ended(s, status), finish(s)}

      {:child_tick, ^port} ->
        s |> requested() |> watched() |> tick() |> loop(out, fun)

      {:child_kill, ^port} ->
        if Port.info(port, :os_pid), do: signal("KILL", s.pid)
        loop(s, out, fun)
    after
      remaining(s.deadline) -> s |> stop(:timeout) |> loop(out, fun)
    end
  end

  defp ended(%{stop: stop}, status) when stop != nil and status != nil,
    do: if(match?({:stop, _}, stop), do: status, else: @timeout_exit)

  defp ended(_s, status), do: status

  defp finish(s) do
    Process.cancel_timer(s.timer)
    if s.kill_ref, do: Process.cancel_timer(s.kill_ref)
    flush(s.port)
    if s.temp_record, do: File.rm(s.temp_record)
    ended_by = s.stop

    %{
      ended_by: ended_by,
      record: s.record,
      command: s.command,
      dir: s.dir,
      deadline_ms: s.deadline_ms
    }
  end

  defp flush(port) do
    receive do
      {:child_tick, ^port} -> flush(port)
      {:child_kill, ^port} -> flush(port)
    after
      0 -> :ok
    end
  end

  defp tick(s) do
    ms = if s.on_tick, do: min(1_000, Watch.span(s.watch)), else: Watch.span(s.watch)
    %{s | timer: Process.send_after(self(), {:child_tick, s.port}, ms)}
  end

  defp requested(%{stop: nil, on_tick: tick} = s) when is_function(tick, 0) do
    case tick.() do
      {:stop, reason} -> stop(s, {:stop, reason})
      _ -> s
    end
  end

  defp requested(s), do: s

  defp watched(%{stop: nil, pid: pid} = s) when is_binary(pid) do
    case Watch.tick(s.watch, now_ms()) do
      {:ok, watch} -> %{s | watch: watch}
      {:hung, quiet_ms} -> stop(s, {:hang, quiet_ms})
    end
  end

  defp watched(s), do: s

  defp stop(%{stop: nil} = s, reason) do
    if s.on_stop, do: s.on_stop.(reason)
    # ⚠️ A child that exited as the stop came has closed its port: no pid to signal.
    if Port.info(s.port, :os_pid), do: signal("TERM", s.pid)
    grace = if s.guarded?, do: @guard_grace_ms, else: @kill_grace_ms
    ref = Process.send_after(self(), {:child_kill, s.port}, grace)
    %{s | stop: reason, deadline: nil, kill_ref: ref}
  end

  defp stop(s, _reason), do: %{s | deadline: nil}

  defp signal(name, pid), do: System.cmd("kill", ["-#{name}", pid], stderr_to_stdout: true)

  defp record(nil, true) do
    path =
      Gatehouse.TempPath.path("gatehouse-child", ".signal")

    {path, path}
  end

  defp record(path, _guarded?), do: {path, nil}

  defp env(opts) do
    from_os = Keyword.get(opts, :os_env, [])

    from_strings =
      for {name, value} <- Keyword.get(opts, :env, []),
          do: {to_charlist(name), if(value, do: to_charlist(value), else: false)}

    from_os ++ from_strings
  end

  defp hang_ms(opts) do
    case opts[:hang_ms] do
      nil ->
        case Queue.hang_ms(opts[:root] || Gatehouse.Config.root()) do
          {:ok, ms} -> ms
          {:error, _} -> 30 * 60_000
        end

      ms ->
        ms
    end
  end

  defp guard do
    case :code.priv_dir(:gatehouse) do
      {:error, _} -> nil
      dir -> dir |> Path.join("heavy_guard.pl") |> then(&if(File.regular?(&1), do: &1))
    end
  end

  defp remaining(nil), do: :infinity
  defp remaining(deadline), do: max(deadline - now_ms(), 0)

  defp now_ms, do: System.monotonic_time(:millisecond)
end
