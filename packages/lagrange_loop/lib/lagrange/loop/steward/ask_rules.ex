defmodule Lagrange.Loop.Steward.AskRules do
  @moduledoc """
  The steward's rules for the common orchestrator asks (`coding-loop/FR-1653`,
  `coding-loop/FR-1654`). Each rule reads one ask row of the verdict stream,
  the stream's later rows and the steward's checkout of the ask's repository
  at its main, and gives the answer text, the reason to close the ask, or nil
  when its trigger does not hold.

  Answer rules: `base_conflict`, `waits_on_task`, `harness_fixed`,
  `overflow`, `waits_on_change`, whose answer holds the run until another
  change lands (`coding-loop/FR-1879`), and `heavy_seat`, the standing
  authorisation of a heavy check on a seat (`coding-loop/FR-10016`). Close rules: `no_answer`, and
  `run_ended` and `orphaned` over the inbox item rows of `items/2`
  (`coding-loop/FR-2262`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Tasks, as: TaskLine
  require Ash.Query

  alias Lagrange.Loop.{Git, Verdicts}
  alias Lagrange.Loop.Steward.Repository
  alias Lagrange.Loop.Store.{Event, Item, Loop, TaskRun}

  @answers ~w(base_conflict waits_on_task harness_fixed overflow waits_on_change heavy_seat)
  @closes ~w(no_answer run_ended orphaned)
  @item_kinds ~w(run_ended orphaned)
  @harness ["the gate failed and named no step, a harness fault", "the machine failed the gate ("]
  @authorise ~r/\b(authori[sz]\w*|approv\w*|allow\w*|permi\w*|go-ahead|sign-off)\b/i
  @heavy ~r/\b(heavy|prepush|full suite|compiled|compile|seats?)\b/i
  @not_heavy ~r/\b(deploy\w*|converge\w*|sudo|root|production|credentials?|secrets?|tokens?|sign(?:ed)?[ -]in|login|contract|push|merge|land\w*|spend|money|billing|delete\w*|drop\w*)\b/i

  @type outcome ::
          {:answer, String.t()} | {:hold, String.t(), String.t()} | {:close, String.t()} | nil

  @doc "The rules an `answer` entry may name."
  @spec answers() :: [String.t()]
  def answers, do: @answers

  @doc "The rules a `close` entry may name."
  @spec closes() :: [String.t()]
  def closes, do: @closes

  @doc """
  The ids of the asks still open in `rows`: no later `closed` row and no
  later `ask` row of their run.
  """
  @spec open([map()]) :: MapSet.t(String.t())
  def open(rows) do
    for(%{"row" => row} = r when row in ["ask", "closed"] <- rows, into: %{}, do: {r["run"], r})
    |> Map.values()
    |> Enum.filter(&(&1["row"] == "ask"))
    |> MapSet.new(& &1["id"])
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

  defp rule("waits_on_change", "blocked: " <> rest, ask, _rows, root) do
    main = Repository.main(root)

    with sha when is_binary(sha) <- Git.commit(root, main),
         change when is_binary(change) <- blocker(root, sha, rest, ask["change"]),
         false <- landed?(root, change, ask["root"]) do
      {:hold, change,
       "hold: #{change} has not landed on main #{String.slice(sha, 0, 12)}; make no edit and end " <>
         "the turn: the steward resumes this run when it lands (steward rule waits_on_change)"}
    else
      _ -> nil
    end
  end

  defp rule("heavy_seat", "blocked: task " <> _ = text, _ask, _rows, _root) do
    with [_, task, what] <-
           Regex.run(~r/^blocked: task (\S+): needs_person: (.*?)(?: \(evidence: .*)?$/s, text),
         true <- what =~ @authorise and what =~ @heavy and not (what =~ @not_heavy) do
      {:answer,
       "authorised by standing rule: heavy work runs on a seat of the loop host, never in this " <>
         "checkout, so it needs no person; run the check in the foreground through the host's " <>
         "`mix` or `mix lagrange.focus`, which send it to a seat and queue while every seat is " <>
         "busy; a prepush or the full suite is the loop's own run on a seat after the task " <>
         "(`gates/FR-1580`): start none, finish task #{task} and end the turn " <>
         "(steward rule heavy_seat)"}
    else
      _ -> nil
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

  # `coding-loop/FR-2262`: a `run_ended` item of a loop that parked no ask,
  # and an `orphaned` item, close once the change landed or a later loop of
  # it started; a `run_ended` one also once an `orphaned` item carries it.
  defp rule(name, _text, %{"row" => "item", "kind" => name} = item, _rows, root)
       when name in @item_kinds do
    change = item["change"]
    ended = item["loop"] && Ash.get(Loop, item["loop"])

    cond do
      not is_binary(change) or not match?({:ok, _}, ended) ->
        nil

      name == "run_ended" and asked?(item["loop"]) ->
        nil

      landed?(root, change, item["root"]) ->
        {:close, "#{change} has landed (steward rule #{name})"}

      later = later_loop(item["root"], change, elem(ended, 1)) ->
        {:close,
         "the watch started loop #{String.slice(later.id, 0, 8)} of #{change} after it " <>
           "(steward rule #{name})"}

      name == "run_ended" and orphaned_item?(item["root"], change) ->
        {:close, "the orphaned item of #{change} carries it (steward rule run_ended)"}

      true ->
        nil
    end
  end

  defp rule(_rule, _text, _ask, _rows, _root), do: nil

  @doc """
  The open `run_ended` and `orphaned` items of the loop repositories
  `roots`, each a stream-shaped row of `repo` (`coding-loop/FR-2262`): `row`
  `item`, `id`, `item`, `kind`, `key`, `change`, `addressee`, `root`, and
  `loop`, the loop id its key names.
  """
  @spec items(String.t(), [Path.t()]) :: [map()]
  def items(_repo, []), do: []

  def items(repo, roots) do
    Item
    |> Ash.Query.filter(
      repo_root in ^roots and kind in ^@item_kinds and is_nil(closed_at) and is_nil(target)
    )
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.read!()
    |> Enum.map(fn item ->
      %{
        "row" => "item",
        "id" => "item:" <> item.id,
        "item" => item.id,
        "kind" => item.kind,
        "key" => item.key,
        "change" => item.change,
        "addressee" => item.addressee,
        "repo" => repo,
        "root" => item.repo_root,
        "loop" => item.key && item.key |> String.split(":") |> List.last()
      }
    end)
  end

  defp asked?(loop_id) do
    TaskRun
    |> Ash.Query.filter(loop_id == ^loop_id and state == :waiting and not is_nil(ask))
    |> Ash.exists?()
  end

  defp later_loop(repo_root, change, ended) do
    Loop
    |> Ash.Query.filter(
      repo_root == ^repo_root and kind == "code" and ^change in changes and
        inserted_at > ^ended.inserted_at
    )
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read_one!()
  end

  defp orphaned_item?(repo_root, change) do
    Item
    |> Ash.Query.filter(
      repo_root == ^repo_root and kind == "orphaned" and change == ^change and is_nil(closed_at)
    )
    |> Ash.exists?()
  end

  @doc """
  Whether `change` has landed (`coding-loop/FR-1879`): archived on the main
  of the steward's checkout `root`, or named by a `landed` event of the run
  store of the loop repository `repo_root`.
  """
  @spec landed?(Path.t(), String.t(), Path.t() | nil) :: boolean()
  def landed?(root, change, repo_root) do
    archived?(root, Repository.main(root), change) or landed_event?(repo_root, change)
  end

  defp landed_event?(repo_root, change) when is_binary(repo_root) do
    Event
    |> Ash.Query.filter(repo_root == ^repo_root and kind == "landed" and change == ^change)
    |> Ash.Query.limit(1)
    |> Ash.read!()
    |> Kernel.!=([])
  end

  defp landed_event?(_repo_root, _change), do: false

  @doc "The text of the answer that resumes a run held on `change`."
  @spec resumed(String.t()) :: String.t()
  def resumed(change),
    do: "#{change} landed: merge main and go on with the task (steward rule waits_on_change)"

  # The first change the ask names, other than the run's own, that exists on
  # main at `sha`, open or archived.
  defp blocker(root, sha, text, own) do
    ~r/\b[a-z0-9]+(?:-[a-z0-9]+)+\b/
    |> Regex.scan(text)
    |> List.flatten()
    |> Enum.uniq()
    |> Enum.reject(&(&1 == own))
    |> Enum.find(&(open?(root, sha, &1) or archived?(root, sha, &1)))
  end

  defp open?(root, sha, change),
    do:
      match?(
        {:ok, _},
        Git.run(root, ["rev-parse", "--verify", "-q", "#{sha}:openspec/changes/#{change}"])
      )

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
      # `coding-loop/FR-2045`: one reader; a `- [~]` task is open.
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
