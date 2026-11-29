defmodule Gatehouse.HeavyRun.Bound do
  @moduledoc """
  The bound of a run that holds a heavy seat through `Gatehouse.HeavyRun.hold/3`
  (`testing/FR-1416`). A watchdog beside the run ends it once it held the
  seat for `heavy_run: [hold_max_minutes:]` of its root (180 when unset), or
  once it and every process it started printed nothing and used under 1% of
  one core for `hang_minutes` (`testing/FR-1356`, 30 when unset). A value of
  0 turns either off.

  The watchdog is the run's group leader, passing every request on to the
  one before it, so it sees the run print. It samples the BEAM's process
  tree with `Gatehouse.HeavyRun.Queue.Watch.tree/2`; the BEAM's own CPU is
  its runtime less the watchdog's own sampling.

  The run's own wait notes (`Gatehouse.HeavyRun.wait_note/1`,
  `testing/FR-1477`) are no output: the watchdog sends them on to stderr,
  as they print outside a holder, and keeps the last one, which its hung
  line names.

  At a bound it prints why, appends `heavy_end` (`end: wall_time` or
  `hung`), stops the run's OS processes as a cancel does (`testing/FR-1354`:
  TERM, then KILL after the grace), removes the run's seat records and halts
  with 124, which frees the seats. No other process ends a holder.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun.{DockerDisk, Records}
  alias Gatehouse.HeavyRun.Queue.Watch

  @hold_max_minutes 180
  @hang_minutes 30
  @kill_grace_ms 10_000
  @reap_every_ms 100
  @exit 124

  @type t :: {pid(), pid()} | nil

  @doc """
  Starts the watchdog of the calling run, which holds the seat as `label`,
  with the bounds of `root`; nil when both are off.
  """
  @spec start(String.t(), Path.t()) :: t()
  def start(label, root) do
    settings = DockerDisk.settings(root)
    hold_ms = ms(Keyword.get(settings, :hold_max_minutes, @hold_max_minutes))
    hang_ms = ms(Keyword.get(settings, :hang_minutes, @hang_minutes))

    if hold_ms == nil and hang_ms == nil do
      nil
    else
      leader = Process.group_leader()

      run = %{
        label: label,
        root: root,
        holder: self(),
        leader: leader,
        hold_ms: hold_ms,
        hang_ms: hang_ms
      }

      watchdog = spawn(fn -> init(run) end)
      :persistent_term.put({__MODULE__, watchdog}, true)
      Process.group_leader(self(), watchdog)
      {watchdog, leader}
    end
  end

  @doc "Whether `pid` is a watchdog `start/2` began and `stop/1` has not ended."
  @spec watchdog?(pid()) :: boolean()
  def watchdog?(pid), do: :persistent_term.get({__MODULE__, pid}, false)

  @doc """
  Ends the watch `start/2` began and gives the run its group leader back.
  The watchdog goes on passing output on for the processes the run started.
  """
  @spec stop(t()) :: :ok
  def stop(nil), do: :ok

  def stop({watchdog, leader}) do
    Process.group_leader(self(), leader)
    :persistent_term.erase({__MODULE__, watchdog})
    send(watchdog, :released)
    :ok
  end

  defp ms(minutes) when is_number(minutes) and minutes > 0, do: round(minutes * 60_000)
  defp ms(_off), do: nil

  defp init(run) do
    now = System.monotonic_time(:millisecond)
    if run.hold_ms, do: Process.send_after(self(), :wall_time, run.hold_ms)
    watch = Watch.new(run.hang_ms, System.pid(), now)
    if run.hang_ms, do: Process.send_after(self(), :tick, Watch.span(watch))

    run
    |> Map.merge(%{
      since: now,
      watch: watch,
      at: now,
      quiet_since: now,
      output?: false,
      last_note: nil
    })
    |> Map.merge(sample(nil))
    |> loop()
  end

  defp loop(run) do
    receive do
      {:io_request, _from, _reply_as, {:put_chars, _enc, Gatehouse.HeavyRun, :note_chars, [text]}} =
          message ->
        send(:standard_error, message)
        loop(%{run | last_note: text})

      {:io_request, _from, _reply_as, request} = message ->
        send(run.leader, message)
        loop(if output?(request), do: %{run | output?: true}, else: run)

      :tick ->
        tick(run)

      :wall_time ->
        stop_run(
          run,
          "held #{minutes(held(run))} min, over the bound of #{minutes(run.hold_ms)} min",
          %{
            "end" => "wall_time",
            "held_ms" => held(run)
          }
        )

      :released ->
        forward(run.leader)
    end
  end

  defp forward(leader) do
    receive do
      {:io_request, _from, _reply_as, {:put_chars, _enc, Gatehouse.HeavyRun, :note_chars, _args}} =
          message ->
        send(:standard_error, message)

      {:io_request, _from, _reply_as, _request} = message ->
        send(leader, message)

      _timer ->
        :ok
    end

    forward(leader)
  end

  defp waited(nil), do: ""
  defp waited(note), do: "; it last waited: #{note}"

  defp output?(request) when is_tuple(request) and elem(request, 0) == :put_chars, do: true
  defp output?({:requests, requests}), do: Enum.any?(requests, &output?/1)
  defp output?(_request), do: false

  # A span is active when the run printed, the tree's pid set changed, or the
  # tree's CPU, the BEAM's runtime less the sampling's, rose by 1% of it.
  defp tick(run) do
    now = System.monotonic_time(:millisecond)
    next = sample(run)
    span = now - run.at

    active =
      run.output? or next.pids != run.pids or
        (next.children_ms - run.children_ms + next.beam_ms - run.beam_ms) * 100 >= span

    quiet_since = if active, do: now, else: run.quiet_since
    run = %{Map.merge(run, next) | at: now, output?: false, quiet_since: quiet_since}

    if now - quiet_since >= run.hang_ms do
      quiet = now - quiet_since

      stop_run(
        run,
        "printed nothing and used no CPU for #{minutes(quiet)} min#{waited(run.last_note)}",
        %{"end" => "hung", "quiet_ms" => quiet}
      )
    else
      Process.send_after(self(), :tick, Watch.span(run.watch))
      loop(run)
    end
  end

  # The tree under the BEAM, the CPU of its OS children, and the BEAM's own
  # runtime less what sampling took, all in ms.
  defp sample(previous) do
    {before, _} = :erlang.statistics(:runtime)
    beam = System.pid()
    {pids, children_ms} = Watch.tree(beam, [beam])
    {after_ms, _} = :erlang.statistics(:runtime)
    spent = if previous, do: previous.spent + after_ms - before, else: after_ms - before

    %{pids: pids, children_ms: children_ms, beam_ms: after_ms - spent, spent: spent}
  end

  defp held(run), do: System.monotonic_time(:millisecond) - run.since

  defp minutes(ms) when rem(ms, 60_000) == 0, do: div(ms, 60_000)
  defp minutes(ms), do: Float.round(ms / 60_000, 2)

  # The holder is suspended first: a run whose command ends would otherwise
  # return and let the VM exit 0 before the halt.
  defp stop_run(run, why, data) do
    :erlang.suspend_process(run.holder)
    IO.puts(run.leader, "heavy run: #{run.label} ended: #{why}")
    data = Map.put(data, "holder", Gatehouse.Events.key(run.label))

    case Gatehouse.Events.append(run.root, "heavy_end", data, source: "heavy_run") do
      :ok -> :ok
      {:error, line} -> IO.puts(run.leader, "heavy run: #{line}")
    end

    stop_children()
    me = System.pid()

    for port <- Gatehouse.HeavyRun.seats() ++ Records.host_seats(),
        match?(%{"pid" => ^me}, Records.read(port)),
        do: File.rm(Records.path(port))

    System.halt(@exit)
  end

  # Every OS process under the BEAM but its port helper: TERM, then KILL
  # what is left after the grace.
  defp stop_children do
    pids = children()
    signal("TERM", pids)
    deadline = System.monotonic_time(:millisecond) + @kill_grace_ms
    reap(deadline)
  end

  defp reap(deadline) do
    case children() do
      [] ->
        :ok

      pids ->
        if System.monotonic_time(:millisecond) >= deadline do
          signal("KILL", pids)
        else
          Process.send_after(self(), :reap, @reap_every_ms)

          receive do
            :reap -> reap(deadline)
          end
        end
    end
  end

  # The BEAM's OS descendants below its direct children: those children are
  # its port helper (`erl_child_setup`), which ends with it.
  defp children do
    children = Enum.group_by(Watch.table(), &elem(&1, 1), &elem(&1, 0))
    helpers = Map.get(children, System.pid(), [])
    below(Enum.flat_map(helpers, &Map.get(children, &1, [])), children, [])
  end

  defp below([], _children, found), do: found

  defp below([pid | rest], children, found),
    do: below(Map.get(children, pid, []) ++ rest, children, [pid | found])

  defp signal(_name, []), do: :ok

  defp signal(name, pids) do
    System.cmd("kill", ["-#{name}" | pids], stderr_to_stdout: true)
    :ok
  end
end
