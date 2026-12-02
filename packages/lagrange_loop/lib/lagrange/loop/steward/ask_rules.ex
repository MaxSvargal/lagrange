defmodule Lagrange.Loop.Steward.AskRules do
  @moduledoc """
  The steward's rules for the common orchestrator asks (`coding-loop/FR-1653`,
  `coding-loop/FR-1654`). Each rule reads one ask row of the verdict stream,
  the stream's later rows and the steward's checkout of the ask's repository
  at its main, and gives the answer text, the reason to close the ask, or nil
  when its trigger does not hold.

  Answer rules: `base_conflict`, `waits_on_task`, `harness_fixed` and
  `overflow`. Close rule: `no_answer`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Tasks, as: TaskLine
  alias Lagrange.Loop.{Git, Verdicts}
  alias Lagrange.Loop.Steward.Repository

  @answers ~w(base_conflict waits_on_task harness_fixed overflow)
  @closes ~w(no_answer)
  @harness ["the gate failed and named no step, a harness fault", "the machine failed the gate ("]

  @type outcome :: {:answer, String.t()} | {:close, String.t()} | nil

  @doc "The rules an `answer` entry may name."
  @spec answers() :: [String.t()]
  def answers, do: @answers

  @doc "The rules a `close` entry may name."
  @spec closes() :: [String.t()]
  def closes, do: @closes

  @doc """
  Whether `ask` is still open in `rows`: no later `closed` row and no later
  `ask` row of its run.
  """
  @spec open?(map(), [map()]) :: boolean()
  def open?(ask, rows) do
    rows
    |> Enum.filter(&(&1["run"] == ask["run"] and &1["row"] in ["ask", "closed"]))
    |> List.last(%{})
    |> Map.get("id") == ask["id"]
  end

  @doc """
  What `rule` gives for `ask`, with `rows` the stream and `root` the
  steward's checkout of the ask's repository.
  """
  @spec decide(String.t(), map(), [map()], Path.t()) :: outcome()
  def decide(rule, ask, rows, root), do: rule(rule, ask["ask"] || "", ask, rows, root)

  defp rule("base_conflict", "the base " <> _ = text, _ask, _rows, _root) do
    case Regex.run(~r/^the base (\S+) moved and conflicts with branch (\S+) in: (.*)$/s, text) do
      [_, base, branch, rest] ->
        paths =
          case String.split(rest, "; merge ", parts: 2) do
            [paths, _] -> paths
            [_cut] -> "the paths the ask names"
          end

        {:answer,
         "merge #{base} (the ref, not a sha) into #{branch} and resolve #{paths}: keep main's lines " <>
           "for code other changes own, re-apply this task's edits on top and regenerate derived " <>
           "files, then commit again (steward rule base_conflict)"}

      nil ->
        nil
    end
  end

  defp rule("waits_on_task", "blocked: task " <> _ = text, ask, _rows, root) do
    with [_, own, why] <- Regex.run(~r/^blocked: task (\S+): (.*)$/s, text),
         {:ok, main, order, tasks} <- tasks(root, ask["change"]),
         at when is_integer(at) <- Enum.find_index(order, &(&1 == own)),
         earlier = Enum.take(order, at),
         [_ | _] = named <- named(why, own, earlier) do
      open = Enum.reject(named, &(tasks[&1] == :done))
      sha = String.slice(main, 0, 12)

      if open != [] do
        {:answer,
         "task #{Enum.join(open, ", ")} of #{ask["change"]} is still open on main #{sha}; make no " <>
           "edit and end the turn: the loop runs task #{own} again once it lands " <>
           "(steward rule waits_on_task)"}
      else
        {:answer,
         "task #{Enum.join(named, ", ")} of #{ask["change"]} is ticked on main #{sha}: merge main " <>
           "into the branch and go on with task #{own} (steward rule waits_on_task)"}
      end
    else
      _ -> nil
    end
  end

  defp rule("harness_fixed", text, ask, rows, _root) do
    if Enum.any?(@harness, &String.starts_with?(text, &1)) do
      later =
        rows
        |> Enum.drop_while(&(&1["id"] != ask["id"]))
        |> Enum.drop(1)
        |> Enum.find(
          &(&1["row"] == "verdict" and &1["repo"] == ask["repo"] and Verdicts.passed?(&1))
        )

      if later,
        do:
          {:answer,
           "the harness fault is gone: the gate row #{later["id"]} passed after this ask; run the " <>
             "check again unchanged (steward rule harness_fixed)"}
    end
  end

  defp rule("overflow", "overflow: " <> _ = text, _ask, _rows, _root) do
    task = with [_, id] <- Regex.run(~r/ task (\d+(?:\.\d+)+)/, text), do: id

    case Regex.run(~r/the rest's estimate (\d+) does not fit (\d+) tokens/, text) do
      [_, estimate, share] ->
        if String.to_integer(estimate) <= String.to_integer(share),
          do: continue(task),
          else: split(task, estimate, share)

      nil ->
        if String.contains?(text, "(the rest fits"), do: continue(task)
    end
  end

  defp rule("no_answer", _text, ask, _rows, root) do
    change = ask["change"]
    main = Repository.main(root)
    sha = String.slice(Git.commit(root, main) || "", 0, 12)

    cond do
      not is_binary(change) or sha == "" ->
        nil

      archived?(root, main, change) ->
        "#{change} is archived on main #{sha}; no task of it is left to answer"

      done?(root, change, ask["task"]) ->
        "task #{ask["task"]} of #{change} is ticked on main #{sha}; nothing is left to commit"

      true ->
        nil
    end
    |> case do
      nil -> nil
      why -> {:close, why <> " (steward rule no_answer)"}
    end
  end

  defp rule(_rule, _text, _ask, _rows, _root), do: nil

  defp continue(task),
    do:
      {:answer,
       "continue: the rest of task #{task} fits a new session's soft share; go on from the kept " <>
         "diff, the blocking findings first (steward rule overflow)"}

  defp split(task, estimate, share),
    do:
      {:answer,
       "split: the rest's estimate #{estimate} does not fit #{share} tokens of a new session; split " <>
         "the rest of task #{task} in tasks.md into subtasks around what is done, each under " <>
         "#{share} tokens, and end the turn (steward rule overflow)"}

  # The task ids `why` names that come before the asking task.
  defp named(why, own, earlier) do
    Regex.scan(~r/\b(\d+(?:\.\d+)+)\b/, why, capture: :all_but_first)
    |> List.flatten()
    |> Enum.uniq()
    |> Enum.filter(&(&1 != own and &1 in earlier))
  end

  defp done?(root, change, task) do
    case tasks(root, change) do
      {:ok, _main, _order, tasks} -> is_binary(task) and tasks[task] == :done
      _ -> false
    end
  end

  # The main commit of the checkout, the task ids of `change` there in file
  # order, and each id to `:done` or `:open`.
  defp tasks(_root, change) when not is_binary(change), do: :error

  defp tasks(root, change) do
    main = Repository.main(root)

    with sha when is_binary(sha) <- Git.commit(root, main),
         {:ok, text} <- Git.run(root, ["show", "#{sha}:openspec/changes/#{change}/tasks.md"]) do
      # `coding-loop/FR-1981`: one reader; a `- [~]` task is open.
      pairs =
        for line <- String.split(text, "\n"),
            task = TaskLine.line(line),
            task && task.id,
            do: {task.id, if(task.box == :ticked, do: :done, else: :open)}

      pairs = Enum.uniq_by(pairs, &elem(&1, 0))
      {:ok, sha, Enum.map(pairs, &elem(&1, 0)), Map.new(pairs)}
    else
      _ -> :error
    end
  end

  defp archived?(root, main, change) do
    case Git.run(root, ["ls-tree", "--name-only", main, "openspec/changes/archive/"]) do
      {:ok, out} ->
        out
        |> String.split("\n", trim: true)
        |> Enum.any?(&String.ends_with?(Path.basename(&1), "-" <> change))

      {:error, _} ->
        false
    end
  end
end
