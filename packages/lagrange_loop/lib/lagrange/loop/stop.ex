defmodule Lagrange.Loop.Stop do
  @moduledoc """
  `mix lagrange.loop stop --loop ID` (`coding-loop/FR-395` to
  `coding-loop/FR-397`): stops the unit of one live loop, keeps the run's
  worktree and commits, finishes the open run `parked` and the loop
  `stopped`, returns its slot to the pool (`coding-loop/FR-1505`), and
  records the `intervention`. `--hold CHANGE` then places
  the `change:` hold, and `--release` drops the loop host's claim, in that
  order, so the watch never sees a free, unheld change. With `--release`, a
  loop that ended `waiting` is finished `stopped` the same way, each waiting
  run ended `abandoned` and its ask closed (`coding-loop/FR-2239`). Nothing is written
  before the unit is confirmed inactive; a unit already gone, whose stop
  `systemctl` refuses, counts as stopped.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Claims, Gc, Inbox, Orchestrator, Slot, Watch}
  alias Lagrange.Loop.Store.{Event, Hold, Lease, Loop, TaskRun}

  @poll 100

  @doc """
  Stops the live loop of `root` whose id starts with `prefix`. Options:
  `:by` (`person` or `orchestrator`, default `person`), `:reason`,
  `:release`, `:hold` (a change of the loop), `:path` (where `systemctl`
  is found, default `PATH`) and `:timeout` (ms the unit has to stop,
  default 30 s). `{:ok, loop}` or `{:error, text}`, which wrote nothing.
  """
  @spec run(Path.t(), String.t(), keyword()) :: {:ok, struct()} | {:error, String.t()}
  def run(root, prefix, opts \\ []) do
    root = Path.expand(root)
    by = if opts[:by] == "orchestrator", do: "orchestrator", else: "person"

    case live(root, prefix) do
      {:ok, loop} ->
        with :ok <- holdable(loop, opts[:hold]),
             :ok <- stop_owner(loop.owner, opts),
             do: {:ok, record(root, loop, by, opts)}

      {:error, _} = error ->
        with true <- opts[:release] == true,
             %Loop{} = loop <- ended_waiting(root, prefix),
             :ok <- holdable(loop, opts[:hold]) do
          {:ok, release_waiting(root, loop, by, opts)}
        else
          {:error, _} = refused -> refused
          _ -> error
        end
    end
  end

  # `coding-loop/FR-2239`: the one loop `prefix` names, when it ended `waiting`.
  defp ended_waiting(root, prefix) do
    case Loop
         |> Ash.Query.for_read(:in_repo, %{repo_root: root, prefix: prefix})
         |> Ash.read!() do
      [%{outcome: :waiting} = loop] -> loop
      _ -> nil
    end
  end

  defp release_waiting(root, loop, by, opts) do
    reason = "answered by stop by #{by}" <> if(r = opts[:reason], do: ": " <> r, else: "")

    TaskRun
    |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id})
    |> Ash.Query.filter(state == :waiting)
    |> Ash.read!()
    |> Enum.each(&Inbox.abandon_run(root, &1, reason))

    record(root, loop, by, opts)
  end

  @doc """
  `mix lagrange.loop pause --change NAME` (`coding-loop/FR-436`): places
  the `change:NAME` hold first, then stops each live code loop of `root`
  that runs NAME as `run/3` with `:release` does. Options as `run/3`.
  `{:ok, stopped}` with the short ids stopped, or `{:error, text}` naming
  each unit that did not stop; the hold stays either way.
  """
  @spec pause_change(Path.t(), String.t(), keyword()) ::
          {:ok, [String.t()]} | {:error, String.t()}
  def pause_change(root, change, opts \\ []) do
    root = Path.expand(root)
    by = if opts[:by] == "orchestrator", do: "orchestrator", else: "person"

    Ash.create!(
      Hold,
      %{
        repo_root: root,
        target: "change:#{change}",
        reason: "paused: " <> (opts[:reason] || "paused"),
        by: by,
        lifts: opts[:lifts] || opts[:event] || "resume --change #{change}",
        event: opts[:event],
        act: opts[:act]
      },
      action: :place
    )

    stop =
      [by: by, reason: opts[:reason] || "paused", release: true] ++
        Keyword.take(opts, [:path, :timeout])

    results =
      for loop <- running(root, change) do
        with {:ok, loop} <- run(root, loop.id, stop), do: {:ok, short(loop)}
      end

    case for({:error, text} <- results, do: text) do
      [] -> {:ok, for({:ok, run} <- results, do: run)}
      errors -> {:error, Enum.join(errors, "\n")}
    end
  end

  @doc """
  `mix lagrange.loop reap --loop RUN`: ends `failed` the live loop of `root`
  whose id starts with `prefix` once its unit or process is gone (found
  through `systemctl` on `path`) and no key of it names another host, with
  an `orphaned` event, so `Lagrange.Loop.Reap.reap/1` keeps and parks its
  open runs and its keys go back. The line saying what it did.
  """
  @spec reap(Path.t(), String.t(), String.t()) :: String.t()
  def reap(root, prefix, path) do
    root = Path.expand(root)

    case live(root, prefix) do
      {:error, text} ->
        "reap: " <> String.replace_prefix(text, "stop: ", "")

      {:ok, loop} ->
        cond do
          loop.owner && Watch.alive?(loop.owner, path) ->
            "reap: loop #{short(loop)} still runs under #{loop.owner}; nothing reaped"

          elsewhere?(loop) ->
            "reap: loop #{short(loop)} holds its keys from another host; nothing reaped"

          true ->
            event(root, loop, "orphaned", %{
              "owner" => loop.owner,
              "by" => "reap",
              "reason" => "reaped by command: its owner is gone"
            })

            Lagrange.Loop.Store.LoopMove.finish(loop, :failed)
            runs = for r <- Lagrange.Loop.Reap.reap(root), r.loop_id == loop.id, do: r.task

            "reap: loop #{short(loop)} #{Enum.join(loop.changes, ", ")} ended failed, " <>
              "its owner #{loop.owner || "(none)"} gone; keys given back" <>
              if(runs == [], do: "", else: "; open runs reaped: #{Enum.join(runs, ", ")}")
        end
    end
  end

  defp elsewhere?(loop) do
    [here | _] = String.split(Lease.holder(), "/")
    mine = here <> "/%"

    Lease
    |> Ash.Query.filter(loop_id == ^loop.id and not like(holder, ^mine))
    |> Ash.exists?()
  end

  defp running(root, change) do
    Loop
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(
      is_nil(outcome) and kind == "code" and fragment("? = ANY(?)", ^change, changes)
    )
    |> Ash.read!()
  end

  defp live(root, prefix) do
    if not String.match?(prefix, ~r/^[0-9a-f-]+$/) do
      {:error, "stop: no live loop starts with #{prefix}"}
    else
      found =
        Loop |> Ash.Query.for_read(:in_repo, %{repo_root: root, prefix: prefix}) |> Ash.read!()

      case Enum.split_with(found, &is_nil(&1.outcome)) do
        {[loop], _} ->
          {:ok, loop}

        {[], []} ->
          {:error, "stop: no live loop starts with #{prefix}"}

        {[], [ended | _]} ->
          {:error, "stop: loop #{short(ended)} already ended #{ended.outcome}; nothing to stop"}

        {live, _} ->
          {:error,
           "stop: #{prefix} matches #{length(live)} live loops (#{Enum.map_join(live, ", ", &short/1)}); give more of the id"}
      end
    end
  end

  defp holdable(_loop, nil), do: :ok

  defp holdable(loop, change) do
    if change in loop.changes,
      do: :ok,
      else:
        {:error,
         "stop: --hold #{change} names a change loop #{short(loop)} does not run (#{Enum.join(loop.changes, ", ")}); nothing stopped"}
  end

  defp stop_owner(nil, _opts),
    do: {:error, "stop: the loop names no unit or process to stop; nothing stopped"}

  defp stop_owner(owner, opts) do
    path = opts[:path] || Lagrange.Env.get("PATH", "")
    deadline = System.monotonic_time(:millisecond) + Keyword.get(opts, :timeout, 30_000)

    case signal(owner, path) do
      :ok ->
        await(owner, path, deadline)

      {:error, text} ->
        if Watch.alive?(owner, path),
          do: {:error, "stop: #{text}; nothing recorded"},
          else: :ok
    end
  end

  defp signal("lagrange-loop-" <> _ = unit, path) do
    case command("systemctl", path, ["--user", "stop", unit]) do
      {_, 0} -> :ok
      {out, code} -> {:error, "systemctl stop #{unit} exited #{code}: #{String.trim(out)}"}
    end
  end

  defp signal(pid, path) do
    if pid == System.pid() do
      {:error, "process #{pid} is this command's own"}
    else
      _ = command("kill", path, [pid])
      :ok
    end
  end

  defp await(owner, path, deadline) do
    cond do
      not Watch.alive?(owner, path) ->
        :ok

      System.monotonic_time(:millisecond) >= deadline ->
        {:error, "stop: #{what(owner)} is still active; nothing recorded and no claim dropped"}

      true ->
        Process.sleep(@poll)
        await(owner, path, deadline)
    end
  end

  defp what("lagrange-loop-" <> _ = unit), do: "unit #{unit}"
  defp what(pid), do: "process #{pid}"

  defp command(name, path, args) do
    exe =
      case :os.find_executable(String.to_charlist(name), String.to_charlist(path)) do
        false -> name
        found -> List.to_string(found)
      end

    Lagrange.Loop.Spawn.cmd(exe, args, stderr_to_stdout: true, deadline: 60_000)
  rescue
    e in ErlangError -> {"#{name}: #{Exception.message(e)}", 127}
  end

  defp record(root, loop, by, opts) do
    reason = opts[:reason]
    run = short(loop)

    for task <- open_runs(loop) do
      ask =
        "stopped by #{by}#{if reason, do: ": " <> reason}; " <>
          "its commits stay on #{task.branch}: mix lagrange.loop run #{task.change} --from #{run}"

      Ash.update!(task, %{ask: ask}, action: :park)
    end

    loop = Lagrange.Loop.Store.LoopMove.finish(loop, :stopped)

    if Slot.slot?(loop.worktree),
      do: Gc.return_slot(root, loop.worktree, loop.base, loop.id)

    event(root, loop, "loop_ended", %{
      "outcome" => "stopped",
      "by" => by,
      "reason" => reason || "stopped"
    })

    command =
      "stop" <>
        if(opts[:hold], do: " --hold", else: "") <> if(opts[:release], do: " --release", else: "")

    event(root, loop, "intervention", %{"command" => "stop", "by" => by, "loop" => run})
    Orchestrator.act(root, "stop", "#{command} --loop #{run}")

    if change = opts[:hold], do: hold(root, change, by, reason)

    if opts[:release] do
      for change <- loop.changes, do: Claims.release(root, change, Claims.loop(root))
    end

    loop
  end

  defp open_runs(loop) do
    TaskRun
    |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id})
    |> Ash.Query.filter(state == :running)
    |> Ash.read!()
  end

  defp event(root, loop, kind, data) do
    Ash.create!(
      Event,
      %{loop_id: loop.id, repo_root: root, change: hd(loop.changes), kind: kind, data: data},
      action: :record
    )
  end

  defp hold(root, change, by, reason) do
    Ash.create!(
      Hold,
      %{
        repo_root: root,
        target: "change:#{change}",
        reason:
          "stop --hold: #{change} is worked outside the loop" <>
            if(reason, do: ": " <> reason, else: ""),
        by: by,
        lifts: "resume --change #{change}"
      },
      action: :place
    )
  end

  defp short(loop), do: String.slice(loop.id, 0, 8)
end
