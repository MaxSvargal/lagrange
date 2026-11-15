defmodule Gatehouse.OpenSpec.Lane do
  @moduledoc """
  A lane's report with its OpenSpec fields (`coding-loop/FR-153`, design
  D4). `report/1` writes `Gatehouse.LaneReport` for a worktree and adds,
  each stamped with the head it was computed at:

  * `tasks`: each task of a change's `tasks.md` that the commits between
    the merge-base with the base and the head tick, with its verify step,
    its `Fault-injection:` and `Caught-by:` lines and those missing; a task
    marked `{no-behavior: ...}` needs neither;
  * `ids`: the requirement and scenario ids the lane's diff under the
    OpenSpec root adds, without the ids the merge-base already held;
  * `changes`: the changes those `tasks.md` files and the commits'
    `Change:` trailers name.
  """
  @moduledoc tier: :public

  alias Gatehouse.{Base, LaneReport}
  alias Gatehouse.OpenSpec.{Ids, TaskLedger}

  @lines ["Fault-injection:", "Caught-by:"]
  @verify ~r/\bVerify\b[^.]*\./
  @no_behavior ~r/\{no-behavior:[^}]*\}/

  @doc "Writes and returns the report of the worktree at `path`."
  @spec report(Path.t()) :: {:ok, LaneReport.report()} | {:error, String.t()}
  def report(path) do
    path = Path.expand(path)

    with {:ok, head} <- git(path, ["rev-parse", "HEAD"]) do
      root = Gatehouse.OpenSpec.settings(path)[:root]
      fork = fork(path, Base.ref(path), head)
      tasks = tasks(path, root, fork, head)

      LaneReport.write(path, %{
        "changes" => changes(path, fork, head, tasks),
        "tasks" => %{"head" => head, "items" => tasks},
        "ids" => %{"head" => head, "items" => ids(path, root, fork, head)}
      })
    else
      :error -> {:error, "#{path} is not a git checkout with a commit"}
    end
  end

  defp fork(path, base, head) do
    case git(path, ["merge-base", base, head]) do
      {:ok, fork} -> fork
      :error -> nil
    end
  end

  defp tasks(_path, _root, nil, _head), do: []

  defp tasks(path, root, fork, head) do
    prefix = Path.split(root) ++ ["changes"]

    for file <- diff_names(path, fork, head, root),
        [change, "tasks.md"] <- [under(file, prefix)],
        held = ticked(show(path, fork, file)),
        task <- TaskLedger.tasks(show(path, head, file)),
        task.ticked?,
        not MapSet.member?(held, task.key),
        do: item(change, task)
  end

  defp under(file, prefix) do
    case Enum.split(Path.split(file), length(prefix)) do
      {^prefix, rest} -> rest
      _ -> nil
    end
  end

  defp ticked(body),
    do: body |> TaskLedger.tasks() |> Enum.filter(& &1.ticked?) |> MapSet.new(& &1.key)

  defp item(change, task) do
    lines = Map.new(@lines, &{&1, note(task.notes, &1)})

    missing =
      if Regex.match?(@no_behavior, task.text),
        do: [],
        else: for(line <- @lines, lines[line] == nil, do: line)

    %{
      "change" => change,
      "id" => task.key,
      "verify" => verify(task.text),
      "fault_injection" => lines["Fault-injection:"],
      "caught_by" => lines["Caught-by:"],
      "missing" => missing,
      "complete" => missing == []
    }
  end

  defp note(notes, line) do
    Enum.find_value(notes, fn note ->
      if String.starts_with?(note, line), do: String.trim(String.replace_prefix(note, line, ""))
    end)
  end

  defp verify(text) do
    case Regex.run(@verify, text) do
      [step] -> step
      nil -> nil
    end
  end

  defp ids(_path, _root, nil, _head), do: []

  defp ids(path, root, fork, head) do
    added =
      case git(path, ["diff", "--unified=0", "--no-color", fork, head, "--", root]) do
        {:ok, diff} ->
          diff
          |> String.split("\n")
          |> Enum.filter(&(String.starts_with?(&1, "+") and not String.starts_with?(&1, "+++")))
          |> Enum.map_join("\n", &String.slice(&1, 1..-1//1))

        :error ->
          ""
      end

    held = MapSet.new(spec_ids(held_lines(path, fork, root)))
    added |> spec_ids() |> Enum.uniq() |> Enum.reject(&MapSet.member?(held, &1))
  end

  defp held_lines(path, fork, root) do
    case System.cmd("git", ["grep", "-h", "-E", "Requirement:|\\{#", fork, "--", root],
           cd: path,
           stderr_to_stdout: true
         ) do
      {out, 0} -> out
      _ -> ""
    end
  end

  defp spec_ids(text), do: Ids.heading_ids(text) ++ Ids.scenario_ids(text)

  defp changes(path, fork, head, tasks) do
    trailers =
      case fork &&
             git(path, ["log", "--format=%(trailers:key=Change,valueonly)", "#{fork}..#{head}"]) do
        {:ok, out} -> String.split(out, "\n", trim: true)
        _ -> []
      end

    Enum.uniq(Enum.map(tasks, & &1["change"]) ++ Enum.map(trailers, &String.trim/1))
  end

  defp diff_names(path, fork, head, root) do
    case git(path, ["diff", "--name-only", "--no-renames", fork, head, "--", root]) do
      {:ok, out} -> String.split(out, "\n", trim: true)
      :error -> []
    end
  end

  defp show(path, rev, file) do
    case System.cmd("git", ["show", "#{rev}:#{file}"], cd: path, stderr_to_stdout: true) do
      {text, 0} -> text
      _ -> ""
    end
  end

  defp git(dir, args) do
    case System.cmd("git", args, cd: dir, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      _ -> :error
    end
  end
end
