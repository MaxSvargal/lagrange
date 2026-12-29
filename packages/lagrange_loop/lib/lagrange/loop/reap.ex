defmodule Lagrange.Loop.Reap do
  @moduledoc """
  Returns a task run left `running` with no process behind it
  (`coding-loop/FR-381`) to `waiting` with the ask, ref and session it
  had, or to `failed` when it has no ask, with a `reaped` event. A
  `running` run is live while its loop has no outcome (the loop's owner
  runs it), or while the `answer` process its newest `answered` event
  names by `mark/0` still runs on this host and boot; a process on another
  host counts as live only while that host holds a live key of the loop
  (`coding-loop/FR-10329`).
  A run whose newest `delivery_started` of an open decision follows its last
  `answered` and `loop_ended` events is left to the delivery pass
  (`coding-loop/FR-736`). A reaped run keeps the decision of a person or the
  orchestrator for one more delivery (`coding-loop/FR-296`).

  A run with no ask whose loop has an `orphaned` event and whose worktree
  still exists is not failed: its working tree is kept under
  `refs/loop/<run8>/<task>` (or, on a clean worktree, the ref an earlier
  reap kept is used as it is), and it is parked on an ask naming the owner
  that ended, with `orphaned: true` in the `reaped` event. The watch answers
  that ask as `rule:orphaned` (`Lagrange.Loop.Watch`) in the tick that reaps
  it, while it answered fewer than `limit/0` times, not counting an answer to
  a stop the watch made itself (`harness` in the `orphaned` event,
  `coding-loop/FR-10174`); past that it alerts the orchestrator and asks no
  person (`coding-loop/FR-10018`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Delivery, Git, Inbox, Worktree}
  alias Lagrange.Loop.Store.{Event, Item, Lease, Loop, TaskRun}

  @rule "rule:orphaned"
  @limit 3
  @lead "the loop's process (owner "

  @doc "the fields that name this OS process in an `answered` event: its pid, start time, host and boot."
  @spec mark() :: %{String.t() => String.t() | nil}
  def mark do
    pid = System.pid()
    [host, boot | _] = String.split(Lease.holder(), "/")
    %{"pid" => pid, "started" => started(pid), "host" => host, "boot" => boot}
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

  @doc """
  The loops of `ids` that ended and that a live `answer` process runs again
  (`coding-loop/FR-381`): they hold their slot and read as running.
  """
  @spec answering([String.t()]) :: MapSet.t(String.t())
  def answering([]), do: MapSet.new()

  def answering(ids) do
    runs = TaskRun |> Ash.Query.filter(loop_id in ^ids and state == :running) |> Ash.read!()

    marks =
      Event
      |> Ash.Query.filter(task_run_id in ^Enum.map(runs, & &1.id) and kind == "answered")
      |> Ash.Query.distinct(:task_run_id)
      |> Ash.Query.distinct_sort(seq: :desc)
      |> Ash.read!()
      |> Map.new(&{&1.task_run_id, &1})

    for run <- runs, gone(marks[run.id], nil, run) == nil, into: MapSet.new(), do: run.loop_id
  end

  defp dead(run) do
    case Ash.get(Loop, run.loop_id) do
      {:ok, %{outcome: nil}} -> nil
      {:ok, loop} -> if delivering?(run), do: nil, else: gone(answered(run), loop.outcome, run)
      {:error, _} -> "its loop is gone"
    end
  end

  # `coding-loop/FR-736`: a delivery started after the run's last `answered`
  # or `loop_ended` event, of a decision still open, is the delivery pass's to judge.
  defp delivering?(run) do
    events =
      Event
      |> Ash.Query.filter(
        (task_run_id == ^run.id and kind in ["delivery_started", "answered"]) or
          (loop_id == ^run.loop_id and kind == "loop_ended")
      )
      |> Ash.Query.sort(seq: :desc)
      |> Ash.Query.limit(1)
      |> Ash.read!()

    match?([%{kind: "delivery_started"}], events) and decided?(run)
  end

  defp decided?(run) do
    target = "ask:" <> run.id

    Item
    |> Ash.Query.filter(target == ^target and is_nil(closed_at) and not is_nil(decision))
    |> Ash.exists?()
  end

  defp gone(nil, outcome, _run), do: "its loop ended #{outcome} and no answer resumed it"

  # `coding-loop/FR-10329`: an answer process is live only on a host and boot that
  # still run it; on another host only while it holds a live key of the loop.
  defp gone(%{data: data}, outcome, run) do
    pid = data["pid"]
    [host, boot | _] = String.split(Lease.holder(), "/")

    cond do
      is_nil(pid) ->
        "its loop ended #{outcome} and its answer recorded no process"

      data["host"] not in [nil, host] ->
        if keyed?(run.loop_id, data["host"]),
          do: nil,
          else: "the answer process #{pid} ran on #{data["host"]}, which holds no live key of it"

      data["boot"] not in [nil, boot] ->
        "the answer process #{pid} ran before #{host} restarted"

      data["started"] && started(pid) == data["started"] ->
        nil

      true ->
        "the answer process #{pid} is gone"
    end
  end

  defp keyed?(loop_id, host) do
    now = DateTime.utc_now()

    Lease
    |> Ash.Query.filter(
      loop_id == ^loop_id and expires_at > ^now and
        fragment("split_part(?, '/', 1)", holder) == ^host
    )
    |> Ash.exists?()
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
          again = spent(root, run)

          run =
            Ash.update!(run, %{ask: run.ask, ref: run.ref, session_id: run.session_id},
              action: :park
            )

          Enum.each(again, &Delivery.failed(root, {run, &1}, reason))
          {"waiting", run, %{}}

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

  # `coding-loop/FR-296`: a decision whose first answer process is gone stays
  # recorded, so the delivery pass delivers it once more; one spent twice, or a
  # rule's, closes its item, so the ask waits on a new answer. The items kept.
  defp spent(root, run) do
    target = "ask:" <> run.id

    {again, spent} =
      Item
      |> Ash.Query.filter(
        repo_root == ^root and target == ^target and is_nil(closed_at) and not is_nil(decision)
      )
      |> Ash.read!()
      |> Enum.split_with(&deliver_again?(run, &1))

    Enum.each(spent, &Ash.update!(&1, %{}, action: :close))
    again
  end

  defp deliver_again?(_run, %{decided_by: "rule:" <> _}), do: false

  defp deliver_again?(run, %{decided_at: at}) do
    Event
    |> Ash.Query.filter(task_run_id == ^run.id and kind == "answered" and inserted_at >= ^at)
    |> Ash.count!() == 1
  end

  @doc """
  The waiting task runs of `root` on their orphan ask (`coding-loop/FR-381`)
  with no decision waiting for delivery: `{run, :resume}` while fewer than
  `limit/0` `answered` events by `rule:orphaned` name it, else `{run, :alert}`.
  With `base`, a commit of `root`, only the answers after that commit's time
  count, so a run past the limit is resumed again once the base moves.
  """
  @spec orphan_asks(Path.t(), String.t() | nil) :: [{struct(), :resume | :alert}]
  def orphan_asks(root, base \\ nil) do
    events =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind in ["reaped", "answered"] and not is_nil(task_run_id))
      |> since(base && committed(root, base))
      |> Ash.read!()

    parked =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "reaped" and fragment("(?->>'orphaned')::boolean", data))
      |> Ash.Query.select([:task_run_id])
      |> Ash.read!()
      |> Enum.map(& &1.task_run_id)

    answers =
      Enum.frequencies(
        for e <- events, e.kind == "answered", e.data["answered_by"] == @rule, do: e.task_run_id
      )

    stops =
      Enum.frequencies(
        for e <- events, e.kind == "reaped", e.data["harness"] == true, do: e.task_run_id
      )

    case Enum.uniq(parked) do
      [] ->
        []

      ids ->
        held = Enum.map(ids, &("ask:" <> &1))

        decided =
          Item
          |> Ash.Query.filter(target in ^held and is_nil(closed_at) and not is_nil(decision))
          |> Ash.read!()
          |> Enum.map(fn %{target: "ask:" <> id} -> id end)

        TaskRun
        |> Ash.Query.filter(
          id in ^(ids -- decided) and state == :waiting and like(ask, ^(@lead <> "%"))
        )
        |> Ash.read!()
        |> Enum.map(&{&1, if(counted(answers, stops, &1.id) < @limit, do: :resume, else: :alert)})
    end
  end

  defp since(query, nil), do: query
  defp since(query, at), do: Ash.Query.filter(query, inserted_at > ^at)

  defp committed(root, commit) do
    with {:ok, out} <- Git.run(root, ["show", "-s", "--format=%cI", commit]),
         {:ok, at, _} <- DateTime.from_iso8601(String.trim(out)),
         do: at,
         else: (_ -> nil)
  end

  # `coding-loop/FR-10174`: an answer to a stop the watch made spends no resume.
  defp counted(answers, stops, id), do: Map.get(answers, id, 0) - Map.get(stops, id, 0)

  @doc """
  Closes each open orphan alert of `root` that `asks`, the result of
  `orphan_asks/1`, no longer alerts: its run was withdrawn, answered or
  ended, or its task ticked (`coding-loop/FR-10198`). The closed items.
  """
  @spec close_alerts(Path.t(), [{struct(), :resume | :alert}]) :: [struct()]
  def close_alerts(root, asks) do
    keep = for {run, :alert} <- asks, do: alert_key(run)

    Item
    |> Ash.Query.filter(
      repo_root == ^root and is_nil(closed_at) and like(key, "harness:%:orphaned") and
        key not in ^keep
    )
    |> Ash.read!()
    |> Enum.map(&Inbox.close_item(&1, "its run no longer waits on its orphan ask"))
  end

  @doc "The key of the orchestrator alert on `run`'s orphan ask past `limit/0`."
  @spec alert_key(struct()) :: String.t()
  def alert_key(run), do: "harness:#{run.change}:#{run.task}:orphaned"

  @doc "Who answers an orphan ask: `rule:orphaned`."
  @spec rule() :: String.t()
  def rule, do: @rule

  @doc "How many times the watch resumes a run, or a change, its process left before it alerts the orchestrator."
  @spec limit() :: pos_integer()
  def limit, do: @limit

  # `coding-loop/FR-381`: a run with no ask whose loop was orphaned and whose
  # worktree still exists; `{worktree, owner, harness}` or `nil`.
  defp orphan(run) do
    with {:ok, loop} <- Ash.get(Loop, run.loop_id),
         true <- is_binary(loop.worktree) and File.dir?(loop.worktree),
         %{data: data} <- orphaned_event(loop) do
      {loop.worktree, data["owner"] || loop.owner, data["harness"] == true}
    else
      _ -> nil
    end
  end

  defp orphaned_event(loop) do
    Event
    |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id})
    |> Ash.Query.filter(kind == "orphaned")
    |> Ash.Query.sort([seq: :desc], prepend?: true)
    |> Ash.Query.limit(1)
    |> Ash.read_one!()
  end

  # Keeps the worktree under the run's ref and parks on the orphan ask; a
  # clean worktree whose ref exists was kept by an earlier reap and parks on
  # that ref as it is. A keep that fails ends the run `failed` with why.
  defp orphaned(run, {worktree, owner, harness}) do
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
          @lead <>
            "#{owner}) ended while #{run.task} was open; the work so far is kept at #{ref} " <>
            "and the watch resumes it, up to #{@limit} times, then alerts the orchestrator"

        {"waiting", Ash.update!(run, %{ask: ask, ref: ref}, action: :park),
         %{"orphaned" => true, "owner" => owner, "harness" => harness}}

      {:error, why} ->
        {"failed", Ash.update!(run, %{}, action: :fault), %{"orphaned" => true, "keep" => why}}
    end
  end

  defp started(pid) do
    case Lagrange.Loop.Spawn.cmd("ps", ["-o", "lstart=", "-p", pid],
           stderr_to_stdout: true,
           deadline: 10_000
         ) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  end
end
