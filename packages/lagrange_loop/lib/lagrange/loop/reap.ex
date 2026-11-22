defmodule Lagrange.Loop.Reap do
  @moduledoc """
  Returns a task run left `running` with no process behind it
  (`coding-loop/FR-381`) to `waiting` with the ask, ref and session it
  had, or to `failed` when it has no ask, with a `reaped` event. A
  `running` run is live while its loop has no outcome (the loop's owner
  runs it), or while the `answer` process its newest `answered` event
  names by `mark/0` still runs; a process on another host counts as live.

  A run with no ask whose loop has an `orphaned` event and whose worktree
  still exists is not failed: its working tree is kept under
  `refs/loop/<run8>/<task>` (or, on a clean worktree, the ref an earlier
  reap kept is used as it is), and it is parked on an ask naming the owner
  that ended, with `orphaned: true` in the `reaped` event. The watch answers
  that ask once, as `rule:orphaned` (`Lagrange.Loop.Watch`); a second orphan
  of the same run waits for a person.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Git, Worktree}
  alias Lagrange.Loop.Store.{Event, Item, Loop, TaskRun}

  @rule "rule:orphaned"

  @doc """
  The fields that name this OS process in an `answered` event: its pid,
  start time, host, and the systemd unit it runs in (`coding-loop/FR-674`).
  """
  @spec mark() :: %{String.t() => String.t() | nil}
  def mark do
    pid = System.pid()
    %{"pid" => pid, "started" => started(pid), "host" => host(), "unit" => unit("self")}
  end

  @doc """
  What runs the `running` task run `run` (`coding-loop/FR-674`): the unit,
  pid and host of the `answer` that resumed it, from its newest `answered`
  event, or the loop's owner while the loop has no outcome; and whether it
  is alive as `reap/1` judges it. An event recorded before `mark/0` named
  the unit takes it from the pid's cgroup on this host.
  """
  @spec process(struct()) :: %{
          unit: String.t() | nil,
          pid: String.t() | nil,
          host: String.t() | nil,
          alive: boolean()
        }
  def process(run) do
    loop = Ash.get(Loop, run.loop_id)
    answer = answered(run)
    alive = is_nil(dead(loop, fn -> answer end))

    case {loop, answer} do
      {{:ok, %{outcome: nil} = loop}, _} ->
        %{unit: loop.owner, pid: nil, host: nil, alive: alive}

      {_, %{data: data}} ->
        local = data["host"] in [nil, host()]
        unit = data["unit"] || if(local && data["pid"], do: unit(data["pid"]))
        %{unit: unit, pid: data["pid"], host: data["host"], alive: alive}

      {{:ok, loop}, nil} ->
        %{unit: loop.owner, pid: nil, host: nil, alive: alive}

      {{:error, _}, nil} ->
        %{unit: nil, pid: nil, host: nil, alive: alive}
    end
  end

  @doc "Parks or fails each `running` task run of `root` that is not live; the runs it reaped."
  @spec reap(Path.t()) :: [struct()]
  def reap(root) do
    TaskRun
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(state == :running)
    |> Ash.read!()
    |> Enum.flat_map(fn run ->
      case dead(run) do
        nil -> []
        reason -> [reaped(root, run, reason)]
      end
    end)
  end

  defp dead(run), do: dead(Ash.get(Loop, run.loop_id), fn -> answered(run) end)

  defp dead({:ok, %{outcome: nil}}, _answer), do: nil
  defp dead({:ok, loop}, answer), do: gone(answer.(), loop.outcome)
  defp dead({:error, _}, _answer), do: "its loop is gone"

  defp gone(nil, outcome), do: "its loop ended #{outcome} and no answer resumed it"

  defp gone(%{data: data}, outcome) do
    pid = data["pid"]

    cond do
      is_nil(pid) -> "its loop ended #{outcome} and its answer recorded no process"
      data["host"] && data["host"] != host() -> nil
      data["started"] && started(pid) == data["started"] -> nil
      true -> "the answer process #{pid} is gone"
    end
  end

  defp answered(run) do
    Event
    |> Ash.Query.filter(task_run_id == ^run.id and kind == "answered")
    |> Ash.Query.sort(seq: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read_one!()
  end

  defp reaped(root, run, reason) do
    {to, run, extra} =
      cond do
        run.ask not in [nil, ""] ->
          spent(root, run)

          {"waiting",
           Ash.update!(run, %{ask: run.ask, ref: run.ref, session_id: run.session_id},
             action: :park
           ), %{}}

        orphan = orphan(run) ->
          orphaned(run, orphan)

        true ->
          {"failed", Ash.update!(run, %{}, action: :fault), %{}}
      end

    Ash.create!(
      Event,
      %{
        loop_id: run.loop_id,
        task_run_id: run.id,
        repo_root: root,
        change: run.change,
        task: run.task,
        kind: "reaped",
        data: Map.merge(%{"task" => run.task, "to" => to, "reason" => reason}, extra)
      },
      action: :record
    )

    run
  end

  # The decision whose answer process is gone was spent: its item closes, so
  # the ask waits on a new answer rather than report the old one decided.
  defp spent(root, run) do
    target = "ask:" <> run.id

    Item
    |> Ash.Query.filter(
      repo_root == ^root and target == ^target and is_nil(closed_at) and not is_nil(decision)
    )
    |> Ash.read!()
    |> Enum.each(&Ash.update!(&1, %{}, action: :close))
  end

  @doc """
  The waiting task runs of `root` parked on an orphan ask (`coding-loop/FR-381`)
  that no `answered` event by `rule:orphaned` names: the ones the watch answers.
  """
  @spec orphan_asks(Path.t()) :: [struct()]
  def orphan_asks(root) do
    events =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind in ["reaped", "answered"] and not is_nil(task_run_id))
      |> Ash.read!()

    parked = for e <- events, e.kind == "reaped", e.data["orphaned"] == true, do: e.task_run_id

    answered =
      for e <- events, e.kind == "answered", e.data["answered_by"] == @rule, do: e.task_run_id

    case Enum.uniq(parked) -- answered do
      [] ->
        []

      ids ->
        TaskRun
        |> Ash.Query.filter(id in ^ids and state == :waiting)
        |> Ash.read!()
    end
  end

  @doc "Who answers an orphan ask: `rule:orphaned`."
  @spec rule() :: String.t()
  def rule, do: @rule

  # `coding-loop/FR-381`: a run with no ask whose loop was orphaned and whose
  # worktree still exists; `{worktree, owner}` or `nil`.
  defp orphan(run) do
    with {:ok, loop} <- Ash.get(Loop, run.loop_id),
         true <- is_binary(loop.worktree) and File.dir?(loop.worktree),
         %{data: data} <- orphaned_event(loop) do
      {loop.worktree, data["owner"] || loop.owner}
    else
      _ -> nil
    end
  end

  defp orphaned_event(loop) do
    Event
    |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id})
    |> Ash.Query.filter(kind == "orphaned")
    |> Ash.Query.limit(1)
    |> Ash.read_one!()
  end

  # Keeps the worktree under the run's ref and parks on the orphan ask; a
  # clean worktree whose ref exists was kept by an earlier reap and parks on
  # that ref as it is. A keep that fails ends the run `failed` with why.
  defp orphaned(run, {worktree, owner}) do
    ref = "refs/loop/#{String.slice(run.id, 0, 8)}/#{run.task}"

    kept =
      try do
        if Git.changed(worktree) == [] and Git.commit(worktree, ref),
          do: :ok,
          else: with({:ok, _} <- Worktree.keep(worktree, ref), do: :ok)
      rescue
        e -> {:error, Exception.message(e)}
      end

    case kept do
      :ok ->
        ask =
          "the loop's process (owner #{owner}) ended while #{run.task} was open; " <>
            "the work so far is kept at #{ref} and the watch resumes it once"

        {"waiting", Ash.update!(run, %{ask: ask, ref: ref}, action: :park),
         %{"orphaned" => true, "owner" => owner}}

      {:error, why} ->
        {"failed", Ash.update!(run, %{}, action: :fault), %{"orphaned" => true, "keep" => why}}
    end
  end

  defp started(pid) do
    case System.cmd("ps", ["-o", "lstart=", "-p", pid], stderr_to_stdout: true) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  end

  @doc "The systemd unit, without `.service`, that the process `pid` (or `\"self\"`) runs in, from its cgroup; nil off Linux."
  @spec unit(String.t()) :: String.t() | nil
  def unit(pid) do
    with {:ok, text} <- File.read("/proc/#{pid}/cgroup"),
         [_, unit] <- Regex.run(~r/\/([^\/\s]+)\.service\s*$/, text) do
      unit
    else
      _ -> nil
    end
  end

  defp host do
    {:ok, name} = :inet.gethostname()
    to_string(name)
  end
end
