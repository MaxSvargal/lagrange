defmodule Lagrange.Loop.BaseChanged do
  @moduledoc """
  The watch's answer to a parked run whose base changed its change
  (`coding-loop/FR-797`): a decision by `rule:base-changed` on the undecided
  ask of each waiting run whose change directory differs between the base
  commit it parked on and the base now, while the base is not in its branch.
  One decision per run and base commit; the delivery of `coding-loop/FR-462`
  then merges the base before the coder's turn.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Decide, Git}
  alias Lagrange.Loop.Store.{Event, Item, TaskRun}

  @rule "rule:base-changed"
  @shown 5

  @doc "The actor of the base-changed answer."
  @spec rule() :: String.t()
  def rule, do: @rule

  @doc """
  Records the base-changed answer on each waiting run of `root` it applies to,
  `base` the loop's base ref; the ids of the runs answered.
  """
  @spec answer(Path.t(), String.t()) :: [String.t()]
  def answer(root, base) do
    root = Path.expand(root)

    case Git.commit(root, base) do
      nil ->
        []

      commit ->
        root
        |> waiting()
        |> Enum.filter(&undecided?(root, &1))
        |> Enum.flat_map(&answered(root, &1, {base, commit}))
    end
  end

  defp answered(root, run, {base, commit}) do
    with at when is_binary(at) <- parked_at(run),
         removed = removed(root, run, commit),
         [_ | _] = paths <- changed(root, {at, commit}, run.change) ++ removed,
         false <- held?(root, commit, run.branch),
         false <- answered_at?(run, commit),
         text = text(root, {at, commit}, {base, run.change}, {paths, removed}),
         {:ok, :decided, _} <- decide(root, run, text) do
      record(root, run, %{"base" => base, "commit" => commit, "from" => at, "paths" => paths})
      [run.id]
    else
      _ -> []
    end
  end

  defp waiting(root) do
    TaskRun
    |> Ash.Query.filter(repo_root == ^root and state == :waiting)
    |> Ash.read!()
  end

  defp undecided?(root, run) do
    target = "ask:" <> run.id

    Item
    |> Ash.Query.filter(
      repo_root == ^root and target == ^target and is_nil(closed_at) and not is_nil(decision)
    )
    |> Ash.read!()
    |> Enum.empty?()
  end

  # The base commit of the run's last waiting verdict: `base_at_park`, else the
  # fork point an older park recorded as `base` (`coding-loop/FR-795`).
  defp parked_at(run) do
    run
    |> events()
    |> Enum.filter(&(&1.kind == "verdict" and &1.data["verdict"] == "waiting"))
    |> List.last()
    |> case do
      %{data: data} -> data["base_at_park"] || data["base"]
      nil -> nil
    end
  end

  defp changed(root, {at, commit}, change) do
    case Git.run(root, ["diff", "--name-only", at, commit, "--", dir(change)]) do
      {:ok, out} -> String.split(out, "\n", trim: true)
      {:error, _} -> []
    end
  end

  # coding-loop/FR-10146: the files the run's ask names (`inspect` of a finding's `{file, message}`)
  # that its branch's fork point holds and the base commit no longer does.
  defp removed(root, run, commit) do
    with ask when is_binary(ask) <- run.ask,
         {:ok, fork} <- Git.run(root, ["merge-base", commit, run.branch]) do
      for [_, file] <- Regex.scan(~r/\{"([^"]+)", /, ask),
          match?({:ok, _}, Git.run(root, ["cat-file", "-e", fork <> ":" <> file])),
          not match?({:ok, _}, Git.run(root, ["cat-file", "-e", commit <> ":" <> file])),
          uniq: true,
          do: file
    else
      _ -> []
    end
  end

  defp held?(root, commit, branch),
    do: match?({:ok, _}, Git.run(root, ["merge-base", "--is-ancestor", commit, branch]))

  defp answered_at?(run, commit),
    do: Enum.any?(events(run), &(&1.kind == "base_changed" and &1.data["commit"] == commit))

  defp text(_root, {_at, commit}, {base, _change}, {_paths, [_ | _] = removed}),
    do:
      "The base #{base} removed #{Enum.join(removed, ", ")} at #{String.slice(commit, 0, 8)}, which " <>
        "this run's red names. The base is merged into the branch before this turn; go on with the task."

  defp text(root, {at, commit}, {base, change}, {paths, []}) do
    log =
      case Git.run(root, [
             "log",
             "--format=%h %s",
             "-#{@shown}",
             "#{at}..#{commit}",
             "--",
             dir(change)
           ]) do
        {:ok, out} -> String.split(out, "\n", trim: true)
        {:error, _} -> []
      end

    "The base #{base} changed this change at #{String.slice(commit, 0, 8)}: " <>
      Enum.join(log, "; ") <>
      ". Changed: " <>
      Enum.join(paths, ", ") <>
      ". The base is merged into the branch before this turn; go on with the task."
  end

  defp decide(root, run, text),
    do:
      Decide.decide(root, {:run, run.id}, text,
        by: :orchestrator,
        person: @rule,
        surface: "watch"
      )

  defp record(root, run, data) do
    Ash.create!(
      Event,
      %{
        loop_id: run.loop_id,
        task_run_id: run.id,
        repo_root: root,
        change: run.change,
        task: run.task,
        kind: "base_changed",
        data: Map.put(data, "task", run.task)
      },
      action: :record
    )
  end

  defp events(run) do
    Event
    |> Ash.Query.filter(task_run_id == ^run.id)
    |> Ash.Query.sort(seq: :asc)
    |> Ash.read!()
  end

  defp dir(change), do: Path.join(["openspec", "changes", change]) <> "/"
end
