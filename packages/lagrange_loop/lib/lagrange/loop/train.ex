defmodule Lagrange.Loop.Train do
  @moduledoc """
  The host's train, run by the watch at each tick: it queues the mirror's
  heads under the intake prefix (`coding-loop/FR-599`) and starts the
  lander of the repository's land queue (`coding-loop/FR-155`) when the
  queue holds an entry no one lands (`coding-loop/FR-598`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Land, as: Queue
  alias Gatehouse.OpenSpec.Land.{Lock, Store}
  alias Lagrange.Loop.{GateClass, Git, Inbox, Land, Verdict, Worktree}
  alias Lagrange.Loop.Store.Event

  require Ash.Query

  @handed ~w(land_queued land_returned land_red landed)
  @window 200
  @relands 2

  @doc """
  Reads the mirror's heads under `land: [intake: PREFIX]`: queues each head
  not queued in a worktree under `worktrees`, pushes a landed entry's merge
  to the mirror's `main`, never `green`, which only the host's check moves
  (`coding-loop/FR-10391`; only a mirror on this machine,
  `coding-loop/FR-685`), opens one inbox item for a returned
  entry keyed by its branch and head, and deletes each settled branch on
  the mirror with its worktree. `opts`: `:prepare` (default true), `:warm`
  (the warm store a new lane is seeded from, `Lagrange.Loop.Worktree.checkout/4`).
  """
  @spec intake(Path.t(), keyword(), Path.t(), keyword()) :: :ok
  def intake(root, config, worktrees, opts \\ []) do
    with prefix when is_binary(prefix) <- config[:land][:intake],
         {:ok, _} <- Git.run(root, ["fetch", "-q", "--prune", "origin"]) do
      %{lander: lander, queue: queue, outcomes: outcomes} = Queue.status(root)
      busy = lander && lander["branch"]

      for {branch, head} <- heads(root, prefix), branch != busy do
        settled = Enum.filter(outcomes, &(&1["branch"] == branch and &1["head"] == head))
        queued? = Enum.any?(queue, &(&1["branch"] == branch and &1["head"] == head))

        case List.last(settled) do
          %{"outcome" => "landed"} = outcome -> landed(root, outcome, worktrees)
          %{"outcome" => "failed"} = outcome -> returned(root, outcome, worktrees)
          nil when queued? -> :queued
          nil -> enqueue(root, {prefix, branch, head}, worktrees, opts)
          %{} -> :settled
        end
      end
    end

    :ok
  end

  defp heads(root, prefix) do
    root
    |> Git.run!([
      "for-each-ref",
      "--format=%(refname) %(objectname)",
      "refs/remotes/origin/" <> prefix
    ])
    |> String.split("\n", trim: true)
    |> Enum.map(fn line ->
      [ref, sha] = String.split(line, " ")
      {String.replace_prefix(ref, "refs/remotes/origin/", ""), sha}
    end)
  end

  defp enqueue(root, {prefix, branch, head}, worktrees, opts) do
    lane = lane(worktrees, branch)

    placed =
      if File.dir?(lane) do
        Git.run(lane, ["reset", "-q", "--hard", head])
      else
        _ = Git.run(root, ["worktree", "prune"])
        _ = Git.run(root, ["branch", "-f", branch, head])

        Worktree.checkout(root, lane, branch,
          prepare: Keyword.get(opts, :prepare, true),
          warm: opts[:warm]
        )
      end

    change =
      case Git.run(root, ["log", "-1", "--format=%(trailers:key=Change,valueonly)", head]) do
        {:ok, ""} -> String.replace_prefix(branch, prefix, "")
        {:ok, change} -> change |> String.split("\n") |> hd()
        {:error, _} -> String.replace_prefix(branch, prefix, "")
      end

    with true <- placed == :ok or match?({:ok, _}, placed),
         {:ok, _} <- Queue.enqueue(root, branch, change: change, lane: lane) do
      record(root, "train_queued", %{"branch" => branch, "head" => head, "change" => change})
    end
  end

  # `coding-loop/FR-685`: the merge goes only to a mirror on this machine.
  defp landed(root, %{"merge" => merge} = outcome, worktrees) do
    push =
      with :ok <- Land.mirror(root) do
        case Git.run(root, ["merge-base", "--is-ancestor", merge, "refs/remotes/origin/main"]) do
          {:ok, _} ->
            {:ok, ""}

          {:error, _} ->
            Git.run(root, ["push", "-q", "origin", merge <> ":refs/heads/main"])
        end
      end

    case push do
      {:ok, _} ->
        record(root, "train_landed", Map.take(outcome, ["branch", "head", "merge"]))
        drop(root, outcome, worktrees)

      {:error, :push, detail} ->
        returned(root, Map.merge(outcome, %{"step" => "push", "finding" => detail}), worktrees)

      {:error, {_, out}} ->
        returned(root, Map.merge(outcome, %{"step" => "push", "finding" => out}), worktrees)
    end
  end

  defp returned(root, %{"branch" => branch, "head" => head} = outcome, worktrees) do
    if Enum.any?(Queue.queue(root), &(&1["branch"] == branch and &1["head"] == head)),
      do: Queue.dequeue(root, branch)

    finding =
      outcome["finding"] |> to_string() |> String.split("\n", trim: true) |> List.first("")

    step = outcome["step"]

    Inbox.open(root, %{
      kind: "train",
      addressee: "orchestrator",
      change: outcome["change"],
      key: "train:#{branch}:#{head}",
      reason: "#{branch} at #{String.slice(head, 0, 9)} returned at #{step}: #{finding}",
      data: %{"branch" => branch, "head" => head, "step" => step, "finding" => finding}
    })

    drop(root, outcome, worktrees)
  end

  defp drop(root, %{"branch" => branch, "head" => head}, worktrees) do
    lease = "--force-with-lease=refs/heads/#{branch}:#{head}"

    _ =
      if Land.mirror(root) == :ok,
        do: Git.run(root, ["push", "-q", lease, "origin", ":refs/heads/" <> branch])

    lane = lane(worktrees, branch)
    _ = if File.exists?(lane), do: Git.run(root, ["worktree", "remove", "--force", lane])
    _ = Git.run(root, ["branch", "-D", branch])
    :ok
  end

  @doc "The lane under `worktrees` the train lands `branch` from."
  @spec lane(Path.t(), String.t()) :: Path.t()
  def lane(worktrees, branch),
    do: Path.join([worktrees, "train", String.replace(branch, "/", "-")])

  @doc """
  The newest landing event of `change` in `root` (`coding-loop/FR-155`):
  `land_queued` while its hand-off waits in the queue, `land_returned` for
  a returned one no repair took yet, `land_red` once a repair took it,
  `landed`, or nil.
  """
  @spec handed(Path.t(), String.t()) :: Event.t() | nil
  def handed(root, change) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(change == ^change and kind in ^@handed)
    |> Ash.read!()
    |> List.last()
  end

  @doc """
  Settles the hand-offs of loop runs (`coding-loop/FR-155`): for each
  change whose newest landing event is `land_queued`, a landed outcome of
  its branch and head is pushed to the mirror's `main` under
  `push: true` (an `unpushed` item otherwise) and recorded `landed` under
  the run's loop; a returned outcome, or an entry gone from the queue
  without one, is recorded `land_returned` with its step and finding
  for the watch to repair (`coding-loop/FR-641`). Either way the lane
  goes; a returned branch stays for its repair.
  """
  @spec handed_off(Path.t(), keyword()) :: :ok
  def handed_off(root, config) do
    %{lander: lander, queue: queue} = Queue.status(root)
    outcomes = Store.outcomes(Store.dir(root), @window)
    waiting = waiting(root)
    superseded(root, config, queue, outcomes, waiting)

    for %{data: %{"branch" => branch, "head" => head}} = event <- waiting do
      settled = Enum.filter(outcomes, &(&1["branch"] == branch and &1["head"] == head))

      queued? =
        Enum.any?(queue, &(&1["branch"] == branch and &1["head"] == head)) or
          (lander != nil and lander["branch"] == branch)

      case List.last(settled) do
        %{"outcome" => "landed", "merge" => merge} ->
          loop_landed(root, config, event, merge)

        %{"outcome" => "superseded", "reason" => "merged"} ->
          loop_landed(root, config, event, head)

        %{"outcome" => "failed"} = outcome ->
          if harness?(outcome),
            do: reland(root, event, outcome, Enum.count(settled, &(&1["outcome"] == "requeued"))),
            else: loop_returned(root, event, outcome["step"], outcome["finding"])

        _ when queued? ->
          :queued

        _ ->
          loop_returned(root, event, "queue", "the entry left the land queue without an outcome")
      end
    end

    :ok
  end

  # A gate step whose finding is the log's preamble or a named harness cause judged nothing
  # of the branch (coding-loop/FR-10240).
  defp harness?(%{"step" => step, "finding" => finding}) when step in ~w(handback prepush) do
    case Verdict.classify(%{exit: 1, log: finding}) do
      {:harness, "unknown"} -> GateClass.noise?(finding)
      {owner, _cause} -> owner == :harness
    end
  end

  defp harness?(_outcome), do: false

  defp reland(root, event, _outcome, relands) when relands < @relands do
    %{"branch" => branch, "lane" => lane} = event.data

    case Queue.enqueue(root, branch, change: event.change, lane: lane) do
      {:ok, _entry} -> :queued
      {:error, finding} -> loop_returned(root, event, "queue", finding)
    end
  end

  defp reland(root, event, outcome, _relands) do
    %{"branch" => branch, "lane" => lane} = event.data

    Inbox.open(root, %{
      kind: "train",
      addressee: "orchestrator",
      change: event.change,
      key: landing_key(event),
      reason:
        "#{event.change} is finished and reviewed; the harness failed its landing gate " <>
          "#{@relands + 1} times (#{outcome["step"]}). " <>
          land_command(root, branch, event.change, lane),
      data: Map.take(outcome, ["branch", "head", "step", "finding"])
    })

    :held
  end

  defp landing_key(%{data: %{"branch" => branch, "head" => head}}),
    do: "landing:#{branch}:#{head}"

  @doc "The words that name `branch` and the command that lands it from `lane`, after `first`."
  @spec land_command(Path.t(), String.t(), String.t(), Path.t(), String.t()) :: String.t()
  def land_command(root, branch, change, lane, first \\ ""),
    do:
      "The branch is #{branch}; land it with, in #{root}: #{first}" <>
        "mix gatehouse.land enqueue #{branch} --change #{change} --lane #{lane}"

  # coding-loop/FR-2070: a failed entry no waiting hand-off names leaves the queue with a
  # `superseded` outcome line and a `train` item naming its head and lane; a lane with
  # uncommitted files stays (coding-loop/FR-10394).
  # An entry whose owner lives is a run landing one task from its own slot: the run settles it,
  # and its lane is the slot its next task works in.
  defp superseded(root, config, queue, outcomes, waiting) do
    named = MapSet.new(waiting, & &1.data["branch"])
    intake = get_in(config, [:land, :intake])

    for %{"branch" => branch, "head" => head} = entry <- queue,
        not MapSet.member?(named, branch),
        not Lock.live?(entry["owner"]),
        not (is_binary(intake) and String.starts_with?(branch, intake)),
        match?(
          %{"outcome" => "failed"},
          outcomes |> Enum.filter(&(&1["branch"] == branch and &1["head"] == head)) |> List.last()
        ) do
      lane = entry["lane"]
      kept? = is_binary(lane) and File.dir?(lane) and Git.changed(lane) != []
      dir = Store.dir(root)

      Store.log(
        dir,
        Map.merge(Map.take(entry, ["branch", "head", "change", "lane"]), %{
          "outcome" => "superseded",
          "reason" => "returned",
          "time" => DateTime.to_iso8601(DateTime.utc_now())
        })
      )

      Inbox.open(root, %{
        kind: "train",
        addressee: "orchestrator",
        change: entry["change"],
        key: "train:#{branch}:#{head}",
        reason:
          "#{branch} at #{String.slice(head, 0, 9)} failed its landing and left the queue" <>
            if(kept?, do: "; its lane #{lane} keeps uncommitted files", else: ""),
        data: %{"branch" => branch, "head" => head, "lane" => lane}
      })

      Queue.dequeue(root, branch)
      if not kept?, do: remove_lane(root, lane)
    end
  end

  defp waiting(root), do: root |> newest() |> Enum.filter(&(&1.kind == "land_queued"))

  @doc """
  The changes in `root` whose newest landing event is `land_returned`: a
  returned hand-off no repair took yet (`coding-loop/FR-10157`).
  """
  @spec returned(Path.t()) :: MapSet.t(String.t())
  def returned(root),
    do: for(e <- newest(root), e.kind == "land_returned", into: MapSet.new(), do: e.change)

  defp newest(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind in ^@handed and not is_nil(change))
    |> Ash.read!()
    |> Enum.group_by(& &1.change)
    |> Enum.map(fn {_change, events} -> List.last(events) end)
  end

  defp loop_landed(root, config, event, merge) do
    %{"branch" => branch} = event.data
    base = event.data["base"] || "main"

    pushed =
      config[:push] == true and Land.mirror(root) == :ok and
        case Git.run(root, ["merge-base", "--is-ancestor", merge, "refs/remotes/origin/" <> base]) do
          {:ok, _} ->
            true

          {:error, _} ->
            match?(
              {:ok, _},
              Git.run(root, ["push", "-q", "origin", merge <> ":refs/heads/" <> base])
            )
        end

    tree = Git.run!(root, ["rev-parse", merge <> "^{tree}"])
    landed = %{"merge" => merge, "tree" => tree, "pushed" => pushed, "branch" => branch}
    loop_event(event, "landed", landed)
    Inbox.close(root, landing_key(event))
    if not pushed, do: unpushed(root, event.change, merge, base)
    if merge != event.data["head"], do: landed_metric(root, event.change, branch, merge)
    remove_lane(root, event.data["lane"])
    _ = Git.run(root, ["branch", "-D", branch])
    :ok
  end

  defp loop_returned(root, event, step, finding) do
    %{"branch" => branch, "head" => head} = event.data

    if Enum.any?(Queue.queue(root), &(&1["branch"] == branch and &1["head"] == head)),
      do: Queue.dequeue(root, branch)

    loop_event(event, "land_returned", %{
      "branch" => branch,
      "head" => head,
      "step" => step,
      "finding" => to_string(finding)
    })

    Inbox.close(root, landing_key(event))
    remove_lane(root, event.data["lane"])
  end

  defp loop_event(event, kind, data) do
    Ash.create!(
      Event,
      %{
        loop_id: event.loop_id,
        repo_root: event.repo_root,
        change: event.change,
        kind: kind,
        data: data
      },
      action: :record
    )
  end

  defp remove_lane(root, lane) do
    _ =
      if is_binary(lane) and File.exists?(lane),
        do: Git.run(root, ["worktree", "remove", "--force", lane])

    _ = Git.run(root, ["worktree", "prune"])
    :ok
  end

  # `coding-loop/FR-1507`: the orchestrator pushes what a landing left local.
  defp unpushed(root, change, merge, base) do
    remote =
      case Git.run(root, ["remote", "get-url", "origin"]) do
        {:ok, url} -> "origin (#{String.trim(url)})"
        _ -> "origin, which #{root} does not have yet"
      end

    reason =
      "#{change} landed on the local #{base} at #{merge}, and the push did not happen: " <>
        "push #{base} to #{remote}"

    key = "unpushed:#{base}"

    Inbox.open(root, %{
      kind: "unpushed",
      addressee: "orchestrator",
      change: change,
      reason: reason,
      evidence: "the landed event of #{change}",
      key: key
    })

    Inbox.revise(root, key, reason)
  end

  defp landed_metric(root, change, branch, merge) do
    env = %{"GATEHOUSE_ACTOR" => "loop", "GATEHOUSE_CHANGE" => change, "GATEHOUSE_LANE" => branch}

    case Gatehouse.OpenSpec.Metrics.Landed.record(root, merge <> "^1", merge,
           source: "loop",
           env: env
         ) do
      :ok -> :ok
      {:error, line} -> IO.puts(:stderr, "loop: #{line}")
    end
  end

  @doc """
  Starts the lander of `root`'s queue through `start` (`fn -> :ok |
  {:error, text} end`) when an entry has no live owner and was not returned
  at its head, no live lander holds the lock, and `land: [auto:]` is not
  false. `:started`, `:idle` or `{:error, text}`, each start recorded; a
  red main starts it all the same (`coding-loop/FR-10026`).
  """
  @spec lander(Path.t(), keyword(), (-> :ok | {:error, String.t()})) ::
          :started | :idle | {:error, String.t()}
  def lander(root, config, start) do
    %{lander: lander, queue: queue, outcomes: outcomes} = Queue.status(root)

    if config[:land][:auto] == false or lander != nil or
         not Enum.any?(queue, &unlanded?(&1, outcomes)) do
      :idle
    else
      started(root, queue, start)
    end
  end

  defp started(root, queue, start) do
    case start.() do
      :ok ->
        record(root, "lander_started", %{"queued" => length(queue)})
        :started

      {:error, text} ->
        record(root, "lander_start_failed", %{"queued" => length(queue), "error" => text})
        {:error, text}
    end
  end

  defp unlanded?(entry, outcomes) do
    not Lock.live?(entry["owner"]) and not returned?(entry, outcomes)
  end

  defp returned?(entry, outcomes) do
    match?(
      %{"outcome" => "failed"},
      outcomes
      |> Enum.filter(&(&1["branch"] == entry["branch"] and &1["head"] == entry["head"]))
      |> List.last()
    )
  end

  defp record(root, kind, data) do
    Ash.create!(Event, %{repo_root: root, kind: kind, data: data}, action: :record)
  end
end
