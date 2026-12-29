defmodule Gatehouse.OpenSpec.Carried do
  @moduledoc """
  What already carries a change (`coding-loop/FR-10011`): the hand-back branches,
  `lane/*` branches `origin` still holds whose work `origin/BASE` does not hold
  (`landed?/4`, `coding-loop/FR-613`), with a
  commit outside it naming the change in a `Change:` trailer, and the commits
  on `origin/BASE` changing a path outside `openspec/` that name in a `Task:`
  trailer a task the base's `tasks.md` leaves open (`coding-loop/FR-10024`),
  unless `tasks.md` names the commit in a `Progress: SHA` line. It reads refs only; a ref that cannot be read is skipped.

  The listing of every branch ends within its budget: a branch git
  did not answer about in time is listed with `known: false` and asked by a later listing.
  """

  alias Gatehouse.OpenSpec.Tasks

  @type handback :: %{
          branch: String.t(),
          head: String.t(),
          committed: integer(),
          changes: [String.t()],
          known: boolean()
        }
  @type landed :: %{commit: String.t(), subject: String.t(), tasks: [String.t()]}

  @lanes "refs/remotes/origin/lane/"
  @landed __MODULE__.Landed
  @landed_max 20_000
  @landed_version 2
  @save_ms 60_000
  @pass_ms 40_000
  @branch_ms 20_000
  @late_ms 600_000
  @empty_tree "4b825dc642cb6eb9a060e54bf8d69288fbee4904"

  @doc """
  The `lane/*` branches of `origin` whose work `origin/BASE` does not hold, oldest head
  first; `known: false` marks one git has not answered about. Asks for at most `:pass_ms`
  in all and `:branch_ms` per branch, the newest first.
  """
  @spec handbacks(Path.t(), keyword()) :: [handback()]
  def handbacks(root, opts \\ []) do
    case main_sha(root) do
      {:ok, main} -> handbacks(root, main, :all, opts)
      :error -> []
    end
  end

  # `wanted` (`:all` or a list of changes) filters on the `Change:` trailers
  # before origin or `landed?/4` is asked anything.
  defp handbacks(root, main, wanted, opts) do
    until = now() + Keyword.get(opts, :pass_ms, @pass_ms)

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

      live = if candidates == [], do: :unknown, else: live_lanes(root, until)
      candidates = Enum.filter(candidates, &live?(live, elem(&1, 0)))
      answers = answers(Path.expand(root), main, candidates, wanted, until, opts)

      found =
        for {ref, head, at, changes} <- candidates,
            answer = Map.get(answers, {head, changes}, :error),
            answer != {:ok, true} do
          %{
            branch: String.replace_prefix(ref, "refs/remotes/origin/", ""),
            head: head,
            committed: String.to_integer(at),
            changes: changes,
            known: answer != :error
          }
        end

      if wanted == :all, do: save(Path.expand(root), main)
      Enum.sort_by(found, & &1.committed)
    else
      _ -> []
    end
  end

  # The answers by head and changes: the kept ones, then what git says of the rest until
  # the pass ends. A branch that outran its own bound waits behind the others.
  defp answers(root, main, candidates, wanted, until, opts) do
    own = Keyword.get(opts, :branch_ms, @branch_ms)

    {kept, open} =
      candidates
      |> Enum.map(fn {_ref, head, at, changes} -> {{root, head, changes}, at} end)
      |> Enum.uniq_by(&elem(&1, 0))
      |> Enum.map(fn {key, at} -> {key, at, kept(key, main)} end)
      |> Enum.split_with(&match?({_, _, {:ok, _}}, &1))

    queue =
      for {{_, head, _} = key, at, _} <- open,
          late <- [known({root, :late, head})],
          wanted != :all or late == nil or now() - late > @late_ms,
          do: {late || :never, -String.to_integer(at), key}

    # An atom sorts after a number, so the never late go first in descending order.
    {never, late} = Enum.split_with(queue, &(elem(&1, 0) == :never))

    asked =
      for {_, _, key} <- Enum.sort(never) ++ Enum.sort(late),
          wanted != :all or now() < until,
          do: {key, ask(main, key, own, if(wanted == :all, do: until))}

    for {{_, head, changes}, answer} <- Enum.map(kept, &{elem(&1, 0), elem(&1, 2)}) ++ asked,
        into: %{},
        do: {{head, changes}, answer}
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
  change no file, or `main` holds the patch of each commit of `main..head`, or a
  `Progress: SHA` line of a `tasks.md` of `changes` on `main` names it, and
  the merges among them add no edit of their own. A ref
  that cannot be read holds nothing back: the answer is false. An
  answer git gave for full shas is kept, over a restart in
  `gatehouse/landed.etf` under the common git directory. At a later `main` a
  true one stands, and a false one until the new commits touch every path the
  merge would change, every path of the commits `main` lacks, or a
  `tasks.md` of `changes`. An answer git does not give in time is false.
  """
  @spec landed?(Path.t(), String.t(), String.t(), [String.t()]) :: boolean()
  def landed?(root, main, head, changes) do
    key = {Path.expand(root), head, changes}

    case kept(key, main) do
      {:ok, answer} -> answer
      :unknown -> ask(main, key, @branch_ms, nil) == {:ok, true}
    end
  end

  @doc "`landed?/4` from the kept answers alone: false when none stands at `main`."
  @spec known_landed?(Path.t(), String.t(), String.t(), [String.t()]) :: boolean()
  def known_landed?(root, main, head, changes),
    do: kept({Path.expand(root), head, changes}, main) == {:ok, true}

  defp kept({root, _head, _changes} = key, main) do
    if sha?(main), do: load(root)

    case sha?(main) && known(key) do
      {^main, answer, _ways} ->
        {:ok, answer}

      {old, answer, ways} ->
        with left when is_list(left) <- left(root, old, main, ways) do
          remember(key, {main, answer, left})
          {:ok, answer}
        end

      _ ->
        :unknown
    end
  end

  # `own` is the branch's bound in ms, `until` the end of the pass; a branch cut by its own
  # bound is late, one the pass cut is asked first by the next.
  defp ask(main, {root, head, changes} = key, own, until) do
    bound = now() + own

    case landed_now(root, main, head, changes, min(bound, until || bound)) do
      {answer, ways} ->
        if sha?(main) and sha?(head) do
          remember(key, {main, answer, ways})
          saved = known({root, :saved})
          if saved == nil or now() - saved > @save_ms, do: save(root, :all)
        end

        {:ok, answer}

      :error ->
        if until == nil or now() < until, do: remember({root, :late, head}, now())
        :error
    end
  end

  # `ways`: the path sets one of which `main` must touch whole before the answer can turn,
  # `nil` when git named none. What is left of each after `old..main`; `:unknown` once one is.
  defp left(_root, _old, _main, nil), do: :unknown

  defp left(root, old, main, ways) do
    moved =
      with nil <- known({root, :moved, old, main}) do
        moved = if ancestor?(root, old, main), do: touched(root, old, main)
        remember({root, :moved, old, main}, moved || :unknown)
        moved || :unknown
      end

    ways = moved != :unknown and Enum.map(ways, &MapSet.difference(&1, moved))
    if ways && not Enum.any?(ways, &Enum.empty?/1), do: ways, else: :unknown
  end

  # Every path a commit of `from..to` changes, a merge's own edits included
  # and a rename as both its names; `nil` when git cannot say.
  defp touched(root, from, to) do
    with {:ok, commits} <-
           git(root, ["log", "--format=", "--name-only", "--no-renames", from <> ".." <> to]),
         {:ok, whole} <- git(root, ["diff", "--name-only", "--no-renames", from <> "..." <> to]) do
      MapSet.new(String.split(commits <> "\n" <> whole, "\n", trim: true))
    else
      _ -> nil
    end
  end

  defp landed_now(root, main, head, changes, until) do
    with false <- ancestor?(root, head, main),
         adds when adds != :nothing <- merge_adds(root, main, head, until),
         {:lacks, lacks} <- lacks(root, main, head, changes, until) do
      tasks = for c <- changes, do: MapSet.new(["openspec/changes/#{c}/tasks.md"])
      {false, if(adds != :error, do: [adds, lacks | tasks])}
    else
      :error -> :error
      _landed -> {true, []}
    end
  end

  defp sha?(ref), do: ref =~ ~r/\A(?:[0-9a-f]{40}|[0-9a-f]{64})\z/

  defp known(key) do
    :ets.lookup_element(@landed, key, 2, nil)
  rescue
    ArgumentError -> nil
  end

  defp remember(key, answer) do
    if :ets.whereis(@landed) == :undefined, do: create()

    if :ets.info(@landed, :size) >= @landed_max, do: :ets.delete_all_objects(@landed)
    :ets.insert(@landed, {key, answer})
  rescue
    ArgumentError -> false
  end

  # The answers of the BEAM before, read once; an unreadable file is no answer.
  defp load(root) do
    if known({root, :saved}) == nil do
      remember({root, :saved}, now())

      with path when is_binary(path) <- landed_path(root),
           {:ok, bytes} <- File.read(path),
           {@landed_version, answers} <- :erlang.binary_to_term(bytes, [:safe]) do
        for {head, changes, main, answer, ways} <- answers,
            do:
              remember(
                {root, head, changes},
                {main, answer, ways && Enum.map(ways, fn way -> MapSet.new(way) end)}
              )
      end
    end
  rescue
    _ -> :ok
  end

  # Writes the answers that stand at `main`, or all of them amid a pass.
  defp save(root, main) do
    remember({root, :saved}, now())

    answers =
      for {{^root, head, changes}, {at, answer, ways}} <- :ets.tab2list(@landed),
          main in [:all, at],
          do: {head, changes, at, answer, ways && Enum.map(ways, &MapSet.to_list/1)}

    if path = landed_path(root) do
      part = "#{path}.#{System.pid()}.#{System.unique_integer([:positive])}"
      File.mkdir_p!(Path.dirname(path))
      File.write!(part, :erlang.term_to_binary({@landed_version, answers}, [:compressed]))
      File.rename!(part, path)
    end
  rescue
    _ -> :ok
  end

  defp landed_path(root) do
    if dir = common_dir(root), do: Path.join([dir, "gatehouse", "landed.etf"])
  end

  # Read from the files, as each listing asks and a git spawn is what it saves.
  defp common_dir(root) do
    dot = Path.join(root, ".git")

    cond do
      File.dir?(dot) -> dot
      File.regular?(dot) -> linked_dir(root, File.read!(dot))
      File.regular?(Path.join(root, "HEAD")) -> root
      true -> nil
    end
  end

  defp linked_dir(root, "gitdir: " <> gitdir) do
    gitdir = gitdir |> String.trim() |> Path.expand(root)

    case File.read(Path.join(gitdir, "commondir")) do
      {:ok, common} -> common |> String.trim() |> Path.expand(gitdir)
      _ -> gitdir
    end
  end

  defp now, do: System.monotonic_time(:millisecond)

  # The table's owner outlives the process that asks first: each tick may be its own.
  defp create do
    caller = self()
    ref = make_ref()

    spawn(fn ->
      made =
        try do
          :ets.new(@landed, [:set, :public, :named_table, read_concurrency: true])
        rescue
          ArgumentError -> nil
        end

      send(caller, ref)
      if made, do: Process.sleep(:infinity)
    end)

    receive do: (^ref -> :ok)
  end

  defp ancestor?(root, head, main),
    do: match?({:ok, _}, git(root, ["merge-base", "--is-ancestor", head, main]))

  # The paths merging `head` would change on `main`, a conflict's included; `:nothing` for none.
  defp merge_adds(root, main, head, until) do
    merge = ["--attr-source=" <> @empty_tree, "merge-tree", "--write-tree", main, head]

    with {out, status} when status in [0, 1] <- bounded(root, merge, until),
         tree when is_binary(tree) <- out |> String.split("\n") |> Enum.find(&sha?/1),
         {names, 0} <-
           bounded(root, ["diff", "--name-only", "--no-renames", main, tree], until) do
      if status == 0 and Enum.empty?(paths(names)), do: :nothing, else: paths(names)
    else
      _ -> :error
    end
  end

  # The paths of the commits of `main..head` whose patch `main` lacks and no `Progress:` line
  # names, else of the edits its merges add of their own; `:nothing` for neither. The merges
  # come last: rebuilding each is the dearest call.
  defp lacks(root, main, head, changes, until) do
    with {cherry, 0} <- bounded(root, ["cherry", main, head], until),
         unlanded = unlanded(root, main, changes, cherry),
         {out, 0} <- bounded(root, lacking(main, head, unlanded), until) do
      lacks = paths(out)
      if unlanded == [] and Enum.empty?(lacks), do: :nothing, else: {:lacks, lacks}
    else
      _ -> :error
    end
  end

  defp unlanded(root, main, changes, cherry) do
    progress = Enum.flat_map(changes, &progress_on(root, main, &1))

    for line <- String.split(cherry, "\n", trim: true),
        ["+", sha] <- [String.split(line)],
        not progress?(progress, sha),
        do: sha
  end

  defp lacking(main, head, []),
    do: ["log", "--format=", "--name-only", "--merges", "--remerge-diff", main <> ".." <> head]

  defp lacking(_main, _head, unlanded),
    do: ["log", "--format=", "--name-only", "--no-renames", "--no-walk" | unlanded]

  # Without the warnings git mixes into the names.
  defp paths(names) do
    for name <- String.split(names, "\n", trim: true),
        not String.starts_with?(name, "warning: "),
        into: MapSet.new(),
        do: name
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
        {:ok, main} -> handbacks(root, main, changes, [])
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
          %{known: false, branch: branch, head: head} ->
            "  git has not said yet whether main holds #{branch} at #{short(head)}: ask again, " <>
              "or land it with `mix lagrange.ship #{branch}`"

          %{branch: branch, head: head} ->
            "  #{branch} at #{short(head)} is not on main: land it with `mix lagrange.ship #{branch}`"

          %{commit: sha, subject: subject, tasks: tasks} ->
            "  #{short(sha)} #{inspect(subject)} on main carries task #{Enum.join(tasks, ", ")}, " <>
              "open in tasks.md: tick it"
        end),
      "\n"
    )
  end

  @doc """
  How a loop run starts on `changes` with what carries them (`coding-loop/FR-10158`,
  `coding-loop/FR-10159`). A landed commit whose task stays open never refuses: it
  is one of `notes`, for the run's prompt. A hand-back refuses while it merges into
  `main` with no conflict, so `mix lagrange.ship` can land it; when every hand-back
  of a change conflicts, the run starts from the newest (`from`, change to ref) and a
  note names it, so its landing resolves the conflict and the work is kept.
  """
  @spec loop_start(Path.t(), [String.t()]) :: %{
          refusals: [String.t()],
          notes: [String.t()],
          from: %{String.t() => String.t()}
        }
  def loop_start(root, changes) do
    found = each(root, changes, [])
    main = main(root)

    Enum.reduce(changes, %{refusals: [], notes: [], from: %{}}, fn change, acc ->
      {branches, commits} = Enum.split_with(Map.get(found, change, []), &is_map_key(&1, :branch))
      {stuck, landable} = Enum.split_with(branches, &conflicts?(root, main, &1.head))
      acc = %{acc | notes: acc.notes ++ Enum.map(commits, &open_task/1)}

      cond do
        landable != [] ->
          %{acc | refusals: acc.refusals ++ [refusal(change, landable)]}

        stuck != [] ->
          %{branch: branch, head: head} = List.last(stuck)

          %{
            acc
            | from: Map.put(acc.from, change, "origin/" <> branch),
              notes:
                acc.notes ++
                  [
                    "this run continues the hand-back #{branch} at #{short(head)}, which " <>
                      "conflicts with main and cannot be shipped: keep its work; the landing " <>
                      "merges main and its conflict is resolved there"
                  ]
          }

        true ->
          acc
      end
    end)
  end

  defp open_task(%{commit: sha, subject: subject, tasks: tasks}) do
    "#{short(sha)} #{inspect(subject)} on main carries task #{Enum.join(tasks, ", ")}, " <>
      "still open in tasks.md: finish that task on top of it, or tick it with its records " <>
      "if its work is complete; do not redo it"
  end

  # Git's text merge, no merge driver run, exits 1 on a conflict.
  defp conflicts?(root, main, head) do
    args = ["-C", root, "--attr-source=" <> @empty_tree, "merge-tree", "--write-tree"]
    match?({_, 1}, System.cmd("git", args ++ [main, head], stderr_to_stdout: true))
  rescue
    _ -> false
  end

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
      progress = progress(body)

      for entry <- String.split(out, "\x1e", trim: true),
          [sha, subject, message, files] <- [String.split(entry, "\x1f")],
          change in trailers(message, "Change"),
          not progress?(progress, sha),
          Enum.any?(String.split(files, "\n", trim: true), &(not openspec?(&1))),
          left = message |> trailers("Task") |> Enum.filter(&MapSet.member?(open, &1)),
          left != [],
          do: %{commit: sha, subject: subject, tasks: left}
    else
      _ -> []
    end
  end

  # The lane branches origin holds now: a remote-tracking ref of a branch
  # deleted or archived on origin is stale and carries nothing. Unreadable
  # origin keeps every tracking ref (the check stays as strict as before).
  defp live_lanes(root, until) do
    listing = ["ls-remote", "--heads", "origin", "refs/heads/lane/*"]

    case bounded(root, listing, min(until, now() + @branch_ms)) do
      {out, 0} ->
        for line <- String.split(out, "\n", trim: true),
            [_sha, "refs/heads/" <> name] <- [String.split(line, "\t")],
            into: MapSet.new(),
            do: name

      _ ->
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

  # A git call that ends by `until` (monotonic ms), with its status; `:error` past it.
  defp bounded(root, args, until) do
    left = until - now()
    git = Gatehouse.Config.override(:git) || "git"

    if left > 0,
      do: Gatehouse.Child.cmd(git, ["-C", root | args], deadline_ms: left, hang_ms: left),
      else: :error
  rescue
    _ -> :error
  end

  defp git(root, args) do
    case System.cmd("git", ["-C", root | args], stderr_to_stdout: true) do
      {out, 0} -> {:ok, out}
      _ -> :error
    end
  rescue
    _ -> :error
  end
end
