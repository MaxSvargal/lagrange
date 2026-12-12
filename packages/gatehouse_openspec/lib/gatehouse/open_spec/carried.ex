defmodule Gatehouse.OpenSpec.Carried do
  @moduledoc """
  What already carries a change (`coding-loop/FR-10011`): the hand-back branches,
  `lane/*` branches `origin` still holds whose work `origin/BASE` does not hold
  (`landed?/4`, `coding-loop/FR-613`), with a
  commit outside it naming the change in a `Change:` trailer, and the commits
  on `origin/BASE` changing a path outside `openspec/` that name a task the
  base's `tasks.md` leaves open, or name the change with no task while none of
  it is ticked, unless `tasks.md` names the commit in a `Progress: SHA` line. It reads refs only; a ref that cannot be read is skipped.
  """

  alias Gatehouse.OpenSpec.Tasks

  @type handback :: %{
          branch: String.t(),
          head: String.t(),
          committed: integer(),
          changes: [String.t()]
        }
  @type landed :: %{commit: String.t(), subject: String.t(), tasks: [String.t()]}

  @doc "The `lane/*` branches of `origin` whose work `origin/BASE` does not hold, oldest head first."
  @spec handbacks(Path.t()) :: [handback()]
  def handbacks(root) do
    main = main(root)
    live = live_lanes(root)

    with {:ok, _} <- git(root, ["rev-parse", "--verify", "-q", main <> "^{commit}"]),
         {:ok, out} <-
           git(root, [
             "for-each-ref",
             "--format=%(refname)%09%(objectname)%09%(committerdate:unix)",
             "refs/remotes/origin/lane/"
           ]) do
      found =
        for line <- String.split(out, "\n", trim: true),
            [ref, head, at] <- [String.split(line, "\t")],
            live?(live, ref),
            not ancestor?(root, head, main),
            {:ok, log} <- [git(root, ["log", "--format=%B%x1e", main <> ".." <> head])],
            changes = log |> trailers("Change") |> Enum.uniq() |> Enum.sort(),
            not landed?(root, main, head, changes) do
          %{
            branch: String.replace_prefix(ref, "refs/remotes/origin/", ""),
            head: head,
            committed: String.to_integer(at),
            changes: changes
          }
        end

      Enum.sort_by(found, & &1.committed)
    else
      _ -> []
    end
  end

  @doc """
  Whether `main` already holds what `head` carries: `head` is on `main`,
  merging it into `main` would change no file, or each commit of
  `main..head` is a merge-free commit whose patch `main` holds or that a
  `Progress: SHA` line of a `tasks.md` of `changes` on `main` names. A ref
  that cannot be read holds nothing back: the answer is false.
  """
  @spec landed?(Path.t(), String.t(), String.t(), [String.t()]) :: boolean()
  def landed?(root, main, head, changes) do
    ancestor?(root, head, main) or no_op_merge?(root, main, head) or
      covered?(root, main, head, changes)
  end

  defp ancestor?(root, head, main),
    do: match?({:ok, _}, git(root, ["merge-base", "--is-ancestor", head, main]))

  defp no_op_merge?(root, main, head) do
    with {:ok, merged} <- git(root, ["merge-tree", "--write-tree", main, head]),
         {:ok, tree} <- git(root, ["rev-parse", main <> "^{tree}"]) do
      merged |> String.split("\n") |> hd() |> String.trim() == String.trim(tree)
    else
      _ -> false
    end
  end

  defp covered?(root, main, head, changes) do
    with {:ok, merges} <- git(root, ["rev-list", "--merges", main <> ".." <> head]),
         "" <- String.trim(merges),
         {:ok, cherry} <- git(root, ["cherry", main, head]) do
      progress = Enum.flat_map(changes, &progress_on(root, main, &1))

      unlanded =
        for line <- String.split(cherry, "\n", trim: true),
            ["+", sha] <- [String.split(line)],
            do: sha

      Enum.all?(unlanded, &progress?(progress, &1))
    else
      _ -> false
    end
  end

  defp progress_on(root, main, change) do
    case git(root, ["show", "#{main}:openspec/changes/#{change}/tasks.md"]) do
      {:ok, body} -> progress(body)
      :error -> []
    end
  end

  @doc """
  What carries `change`: its hand-backs other than `opts[:except]` (the branch
  the caller would create), then its landed commits whose tasks stay open.
  """
  @spec of(Path.t(), String.t(), keyword()) :: [handback() | landed()]
  def of(root, change, opts \\ []) do
    branches = for h <- handbacks(root), change in h.changes, h.branch != opts[:except], do: h
    branches ++ landed(root, change)
  end

  @doc "The refusal naming what carries `change`, each with the way to land or tick it."
  @spec refusal(String.t(), [handback() | landed()]) :: String.t()
  def refusal(change, carried) do
    Enum.join(
      ["#{change} is carried already; land or tick it instead of starting it again:"] ++
        Enum.map(carried, fn
          %{branch: branch, head: head} ->
            "  #{branch} at #{short(head)} is not on main: land it with `mix lagrange.ship #{branch}`"

          %{commit: sha, subject: subject, tasks: tasks} ->
            "  #{short(sha)} #{inspect(subject)} on main carries #{task_ids(tasks)}, " <>
              "open in tasks.md: tick it"
        end),
      "\n"
    )
  end

  defp task_ids([]), do: "the change"
  defp task_ids(tasks), do: "task " <> Enum.join(tasks, ", ")

  defp landed(root, change) do
    main = main(root)

    with {:ok, body} <- git(root, ["show", "#{main}:openspec/changes/#{change}/tasks.md"]),
         {:ok, out} <-
           git(root, [
             "log",
             main,
             "-F",
             "--grep=Change: " <> change,
             "--format=%x1e%H%x1f%s%x1f%B%x1f",
             "--name-only"
           ]) do
      tasks = Tasks.parse(body)
      open = for t <- tasks, t.box != :ticked, t.id, into: MapSet.new(), do: t.id
      ticked? = Enum.any?(tasks, &(&1.box == :ticked))
      progress = progress(body)

      for entry <- String.split(out, "\x1e", trim: true),
          [sha, subject, message, files] <- [String.split(entry, "\x1f")],
          change in trailers(message, "Change"),
          not progress?(progress, sha),
          Enum.any?(String.split(files, "\n", trim: true), &(not openspec?(&1))),
          ids = trailers(message, "Task"),
          left = Enum.filter(ids, &MapSet.member?(open, &1)),
          left != [] or (ids == [] and not ticked?),
          do: %{commit: sha, subject: subject, tasks: left}
    else
      _ -> []
    end
  end

  # The lane branches origin holds now: a remote-tracking ref of a branch
  # deleted or archived on origin is stale and carries nothing. Unreadable
  # origin keeps every tracking ref (the check stays as strict as before).
  defp live_lanes(root) do
    case git(root, ["ls-remote", "--heads", "origin", "refs/heads/lane/*"]) do
      {:ok, out} ->
        for line <- String.split(out, "\n", trim: true),
            [_sha, "refs/heads/" <> name] <- [String.split(line, "\t")],
            into: MapSet.new(),
            do: name

      :error ->
        :unknown
    end
  end

  defp live?(:unknown, _ref), do: true
  defp live?(live, "refs/remotes/origin/" <> name), do: MapSet.member?(live, name)

  defp openspec?(path), do: String.starts_with?(path, "openspec/")

  # A `Progress: SHA` line in tasks.md names a landed commit as part of an open
  # task, not its whole: that commit carries nothing (coding-loop/FR-10011/S4).
  defp progress(body) do
    for [_, sha] <- Regex.scan(~r/^[ \t-]*Progress:[ \t]*([0-9a-f]{7,40})\b/m, body), do: sha
  end

  defp progress?(shas, sha), do: Enum.any?(shas, &String.starts_with?(sha, &1))

  defp trailers(text, key) do
    for [_, value] <- Regex.scan(~r/^#{key}:[ \t]*(\S+)[ \t]*$/m, text), do: value
  end

  defp main(root) do
    case Gatehouse.Base.ref(root) do
      "origin/" <> _ = ref -> ref
      base -> "origin/" <> base
    end
  end

  defp short(sha), do: String.slice(sha, 0, 12)

  defp git(root, args) do
    case System.cmd("git", ["-C", root | args], stderr_to_stdout: true) do
      {out, 0} -> {:ok, out}
      _ -> :error
    end
  rescue
    _ -> :error
  end
end
