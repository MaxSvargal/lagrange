defmodule Lagrange.Loop.Train do
  @moduledoc """
  The host's train, run by the watch at each tick: it queues the mirror's
  heads under the intake prefix (`coding-loop/FR-599`) and starts the
  lander of the repository's land queue (`coding-loop/FR-155`) when the
  queue holds an entry no one lands (`coding-loop/FR-598`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Land, as: Queue
  alias Gatehouse.OpenSpec.Land.Lock
  alias Lagrange.Loop.{Git, Inbox, Land, Worktree}
  alias Lagrange.Loop.Store.Event

  @doc """
  Reads the mirror's heads under `land: [intake: PREFIX]`: queues each head
  not queued in a worktree under `worktrees`, pushes a landed entry's merge
  to the mirror's `main` and `green` (only a mirror on this machine,
  `coding-loop/FR-685`), opens one inbox item for a returned
  entry keyed by its branch and head, and deletes each settled branch on
  the mirror with its worktree. `opts`: `:prepare` (default true).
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
        Worktree.checkout(root, lane, branch, prepare: Keyword.get(opts, :prepare, true))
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
            refspecs = [merge <> ":refs/heads/main", merge <> ":refs/heads/green"]
            Git.run(root, ["push", "-q", "--atomic", "origin" | refspecs])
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

  defp lane(worktrees, branch),
    do: Path.join([worktrees, "train", String.replace(branch, "/", "-")])

  @doc """
  Starts the lander of `root`'s queue through `start` (`fn -> :ok |
  {:error, text} end`) when an entry has no live owner and was not returned
  at its head, no live lander holds the lock, and `land: [auto:]` is not
  false. `:started`, `:idle` or `{:error, text}`, each start recorded; a
  red main's landing hold (`Lagrange.Loop.Land.held/2`) starts nothing and is
  the error.
  """
  @spec lander(Path.t(), keyword(), (-> :ok | {:error, String.t()})) ::
          :started | :idle | {:error, String.t()}
  def lander(root, config, start) do
    %{lander: lander, queue: queue, outcomes: outcomes} = Queue.status(root)

    if config[:land][:auto] == false or lander != nil or
         not Enum.any?(queue, &unlanded?(&1, outcomes)) do
      :idle
    else
      with :ok <- held(root), do: started(root, queue, start)
    end
  end

  defp held(root) do
    case Land.held(root) do
      :ok -> :ok
      {:error, :hold, detail} -> {:error, detail}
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
