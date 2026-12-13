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

  @lanes "refs/remotes/origin/lane/"
  @landed __MODULE__.Landed
  @landed_max 20_000
  @empty_tree "4b825dc642cb6eb9a060e54bf8d69288fbee4904"

  @doc "The `lane/*` branches of `origin` whose work `origin/BASE` does not hold, oldest head first."
  @spec handbacks(Path.t()) :: [handback()]
  def handbacks(root) do
    case main_sha(root) do
      {:ok, main} -> handbacks(root, main, :all)
      :error -> []
    end
  end

  # `wanted` (`:all` or a list of changes) filters on the `Change:` trailers
  # before origin or `landed?/4` is asked anything.
  defp handbacks(root, main, wanted) do
    with {:ok, refs} <-
           git(root, [
             "for-each-ref",
             "--no-merged=" <> main,
             "--format=%(refname)%09%(objectname)%09%(committerdate:unix)",
             @lanes
           ]),
         {:ok, log} <-
           git(root, [
             "log",
             "--format=%H%x1f%P%x1f%B%x1e",
             "--glob=" <> @lanes <> "*",
             "--not",
             main
           ]) do
      graph = graph(log)

      candidates =
        for line <- String.split(refs, "\n", trim: true),
            [ref, head, at] <- [String.split(line, "\t")],
            changes = changes_of(graph, head),
            wanted == :all or Enum.any?(changes, &(&1 in wanted)),
            do: {ref, head, at, changes}

      live = if candidates == [], do: :unknown, else: live_lanes(root)

      found =
        for {ref, head, at, changes} <- candidates,
            live?(live, ref),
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

  # Each lane commit off `main`: its parents and the changes its `Change:` trailers name.
  defp graph(log) do
    for entry <- String.split(log, "\x1e", trim: true),
        [sha, parents, body] <- [entry |> String.trim_leading() |> String.split("\x1f", parts: 3)],
        into: %{},
        do: {sha, {String.split(parents), trailers(body, "Change")}}
  end

  # The changes `main..head` names, walked in `graph`.
  defp changes_of(graph, head), do: walk([head], graph, MapSet.new(), [])

  defp walk([], _graph, _seen, acc), do: acc |> Enum.uniq() |> Enum.sort()

  defp walk([sha | rest], graph, seen, acc) do
    case graph do
      %{^sha => {parents, changes}} ->
        if MapSet.member?(seen, sha),
          do: walk(rest, graph, seen, acc),
          else: walk(parents ++ rest, graph, MapSet.put(seen, sha), changes ++ acc)

      _ ->
        walk(rest, graph, seen, acc)
    end
  end

  @doc """
  Whether `main` already holds what `head` carries: `head` is on `main`,
  merging it into `main` with git's text merge, no merge driver run, would
  change no file, or each commit of
  `main..head` is a merge-free commit whose patch `main` holds or that a
  `Progress: SHA` line of a `tasks.md` of `changes` on `main` names. A ref
  that cannot be read holds nothing back: the answer is false. A true answer
  for full shas is kept for the BEAM's life.
  """
  @spec landed?(Path.t(), String.t(), String.t(), [String.t()]) :: boolean()
  def landed?(root, main, head, changes) do
    key = {Path.expand(root), main, head, changes}

    cond do
      not (sha?(main) and sha?(head)) -> landed_now?(root, main, head, changes)
      known?(key) -> true
      landed_now?(root, main, head, changes) -> remember(key)
      true -> false
    end
  end

  defp landed_now?(root, main, head, changes) do
    ancestor?(root, head, main) or no_op_merge?(root, main, head) or
      covered?(root, main, head, changes)
  end

  defp sha?(ref), do: ref =~ ~r/\A(?:[0-9a-f]{40}|[0-9a-f]{64})\z/

  defp known?(key) do
    :ets.member(@landed, key)
  rescue
    ArgumentError -> false
  end

  defp remember(key) do
    if :ets.whereis(@landed) == :undefined,
      do: :ets.new(@landed, [:set, :public, :named_table, read_concurrency: true])

    if :ets.info(@landed, :size) >= @landed_max, do: :ets.delete_all_objects(@landed)
    :ets.insert(@landed, {key})
    true
  rescue
    ArgumentError -> true
  end

  defp ancestor?(root, head, main),
    do: match?({:ok, _}, git(root, ["merge-base", "--is-ancestor", head, main]))

  defp no_op_merge?(root, main, head) do
    with {:ok, merged} <-
           git(root, ["--attr-source=" <> @empty_tree, "merge-tree", "--write-tree", main, head]),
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
  def of(root, change, opts \\ []), do: root |> each([change], opts) |> Map.get(change, [])

  @doc """
  `of/3` for each of `changes` at once, as a map; a change nothing carries is
  absent. Only lane refs a commit of which names one of `changes` in a
  `Change:` trailer are tested against `main`.
  """
  @spec each(Path.t(), [String.t()], keyword()) :: %{String.t() => [handback() | landed()]}
  def each(_root, [], _opts), do: %{}

  def each(root, changes, opts) do
    branches =
      case main_sha(root) do
        {:ok, main} -> handbacks(root, main, changes)
        :error -> []
      end

    for change <- changes,
        found =
          for(h <- branches, change in h.changes, h.branch != opts[:except], do: h) ++
            landed(root, change),
        found != [],
        into: %{},
        do: {change, found}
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

  defp main_sha(root) do
    case git(root, ["rev-parse", "--verify", "-q", main(root) <> "^{commit}"]) do
      {:ok, sha} -> {:ok, String.trim(sha)}
      :error -> :error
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
