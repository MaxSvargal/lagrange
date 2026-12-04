defmodule Ops.LoopRehearsal do
  @moduledoc """
  A diff against the base (`Gatehouse.Base`) that changes the loop's
  accounting, `runner.ex`, `prompt.ex`, `status.ex` or a file under `agent/`
  in `packages/lagrange_loop/lib/lagrange/loop/`, needs
  `openspec/changes/CHANGE/rehearsal.txt` for each change the branch names,
  written by `mix lagrange.loop rehearse CHANGE` on this tree of
  `packages/lagrange_loop/lib` (`coding-loop/FR-246`). At `precommit` it
  judges the changes the commit touches, during a merge those the work's
  diff from the base touches and the paths whose version is neither
  side's (`coding-loop/FR-669`), not the ones the merge brings in; in
  `prepush` and the landing, the lane's own changes: those whose
  directory the diff touches or that a
  `Change:` trailer of the range names. There, when every accounting edit
  is committed under a change, a record may also hold the tree where its
  change landed, or for a change that leaves the accounting alone the tree
  of its newest own commit, so a later commit of another change leaves it
  current. A missing or stale record of any
  other open change is one base note naming them and
  `mix lagrange.loop rehearse --stale`, and fails nothing
  (`coding-loop/FR-390`). That command selects through `pending/2`, which
  takes every open non-draft change with no record whatever base it
  resolves (`coding-loop/FR-608`).
  """

  alias Gatehouse.Base

  @lib "packages/lagrange_loop/lib"
  @loop @lib <> "/lagrange/loop/"
  @accounting ~w(runner.ex prompt.ex status.ex)

  @doc "The step's outcome over `root`; `base:` defaults to the resolved base."
  @spec run(Path.t(), keyword()) :: :ok | {:error, String.t()} | {:skipped, String.t()}
  def run(root, opts \\ []) do
    case judge(root, opts) do
      {:ok, _report} -> :ok
      other -> other
    end
  end

  @doc """
  The scope a step's arguments name (`coding-loop/FR-360`): `--scope all` or
  `--scope touched`, `touched` when absent. The environment decides nothing.
  """
  @spec parse_scope([String.t()]) :: {:ok, :all | :touched} | {:error, String.t()}
  def parse_scope(argv) do
    case OptionParser.parse(argv, strict: [scope: :string]) do
      {[], _args, []} -> {:ok, :touched}
      {[scope: "all"], _args, []} -> {:ok, :all}
      {[scope: "touched"], _args, []} -> {:ok, :touched}
      _other -> {:error, "loop.rehearsal takes `--scope all` or `--scope touched`"}
    end
  end

  @doc """
  The step as the gate runs it over `argv`: the outcome with a report of the
  scope and the number of changes judged (`testing/FR-1235`).
  """
  @spec step(Path.t(), [String.t()]) ::
          {:ok, map()} | {:error, String.t()} | {:skipped, String.t()}
  def step(root, argv) do
    with {:ok, scope} <- parse_scope(argv),
         {:ok, report} <- judge(root, scope: scope) do
      if report.note && report.judged > 0, do: Mix.shell().info(report.note)
      if report.base_note, do: Mix.shell().info(report.base_note)
      {:ok, report}
    end
  end

  @doc """
  Like `run/2`, with `{:ok, %{scope:, judged:, note:, base_note:}}` for a
  pass; `base_note` names the other open changes whose record is stale, or
  is `nil`.
  """
  @spec judge(Path.t(), keyword()) ::
          {:ok, map()} | {:error, String.t()} | {:skipped, String.t()}
  def judge(root, opts \\ []) do
    base = Keyword.get_lazy(opts, :base, fn -> Base.ref(root) end)
    scope = scope(opts)

    with nil <- Base.skip(root, base),
         {:ok, changes} <- Base.changes(root, base),
         {:ok, fork} <- Base.fork(root, base) do
      paths = Enum.map(changes, &elem(&1, 1))

      if Enum.any?(paths, &accounting?/1) do
        names = names(root, fork, paths, scope)
        at = demand(root, fork, names, scope)

        with {:ok, note} <- verdict(root, names, at),
             do:
               {:ok,
                %{
                  scope: scope,
                  judged: length(names),
                  unit: "changes",
                  note: note,
                  base_note: base_note(root, names -- Map.keys(at))
                }}
      else
        {:ok,
         %{
           scope: scope,
           judged: 0,
           unit: "changes",
           note: "the diff touches no loop accounting file",
           base_note: nil
         }}
      end
    else
      reason when is_binary(reason) -> {:skipped, reason}
      {:error, message} -> {:error, message}
    end
  end

  @doc """
  The tree hash of `packages/lagrange_loop/lib` in the working tree at
  `root`, tracked and untracked files, or `nil`.
  """
  @spec tree(Path.t()) :: String.t() | nil
  def tree(root) do
    with tree when is_binary(tree) <- Gatehouse.Gates.tree_hash(root),
         {sub, 0} <-
           System.cmd("git", ["rev-parse", "#{tree}:#{@lib}"],
             cd: root,
             stderr_to_stdout: true
           ) do
      String.trim(sub)
    else
      _ -> nil
    end
  end

  @doc "The open changes whose `rehearsal.txt` records another tree of `packages/lagrange_loop/lib` than `root`'s working tree."
  @spec stale(Path.t()) :: [String.t()]
  def stale(root) do
    case tree(root) do
      nil -> []
      tree -> Enum.reject(open(root), &(recorded(root, &1) == tree))
    end
  end

  @doc """
  The changes to rehearse before a prepush: the open ones whose record is
  stale, and, when the diff changes the loop's accounting, each change the
  `loop.rehearsal` step names at `--scope all` whose record, open or
  archived, is missing or stale (`coding-loop/FR-266`): the set that step
  rejects, so a rehearsal of it passes the step. A change archived on the
  branch is rehearsed into its archived directory; a deleted one is not.
  Every open change that is not a draft and has no `rehearsal.txt` joins
  the set whatever base resolves and whatever the diff touches
  (`coding-loop/FR-608`), so the person's run and the gate's agree.
  `mix lagrange.loop rehearse --stale` selects through this function in the
  workspace (`config/config.exs`).
  """
  @spec pending(Path.t(), keyword()) :: [String.t()]
  def pending(root, opts \\ []) do
    base = Keyword.get_lazy(opts, :base, fn -> Base.ref(root) end)

    named =
      with nil <- Base.skip(root, base),
           {:ok, changes} <- Base.changes(root, base),
           {:ok, fork} <- Base.fork(root, base),
           paths = Enum.map(changes, &elem(&1, 1)),
           true <- Enum.any?(paths, &accounting?/1) do
        tree = tree(root)
        names = names(root, fork, paths, :all)
        at = demand(root, fork, names, :all)

        for name <- names,
            not gone?(root, name),
            tree != nil and not current?(root, name, tree, at),
            do: name
      else
        _ -> []
      end

    Enum.uniq(stale(root) ++ named ++ missing_records(root))
  end

  # The open changes, drafts aside, with no `rehearsal.txt`, independent of
  # the base (`coding-loop/FR-608`).
  defp missing_records(root) do
    root
    |> Path.join("openspec/changes/*")
    |> Path.wildcard()
    |> Enum.filter(&File.dir?/1)
    |> Enum.map(&Path.basename/1)
    |> Enum.reject(&(&1 == "archive" or draft?(root, &1)))
    |> Enum.reject(&File.exists?(Path.join(root, "openspec/changes/#{&1}/rehearsal.txt")))
    |> Enum.sort()
  end

  @doc """
  The path, relative to `root`, a rehearsal of `name` writes its record to:
  the open change's, or its newest archived directory's when the open one is
  gone, as `mix lagrange.loop rehearse` writes it.
  """
  @spec record(Path.t(), String.t()) :: String.t()
  def record(root, name) do
    open = "openspec/changes/#{name}"

    archived =
      root
      |> Path.join("openspec/changes/archive/????-??-??-#{name}")
      |> Path.wildcard()
      |> Enum.map(&Path.relative_to(&1, root))

    dir =
      if File.dir?(Path.join(root, open)) or archived == [], do: open, else: Enum.max(archived)

    Path.join(dir, "rehearsal.txt")
  end

  defp accounting?(@loop <> rest),
    do: rest in @accounting or String.starts_with?(rest, "agent/")

  defp accounting?(_path), do: false

  defp scope(opts), do: Keyword.get(opts, :scope, :touched)

  # The changes whose directory the paths touch, drafts left out: a draft holds
  # no implementation and cannot change the loop (`coding-loop/FR-246/S8`).
  defp changes_in(root, paths) do
    for "openspec/changes/" <> rest <- paths,
        [name, _file] <- [String.split(rest, "/", parts: 2)],
        name != "archive",
        not draft?(root, name),
        do: name
  end

  defp draft?(root, name) do
    with {:ok, text} <- File.read(Path.join(root, "openspec/changes/#{name}/.openspec.yaml")),
         {:ok, metadata} <- Gatehouse.OpenSpec.Metadata.parse(text) do
      Gatehouse.OpenSpec.Metadata.text(metadata, "status") == "draft"
    else
      _ -> false
    end
  end

  defp trailers(root, range) do
    {log, 0} =
      System.cmd(
        "git",
        ["log", "--format=%(trailers:key=Change,valueonly,separator=%x0A)", range],
        cd: root
      )

    String.split(log, "\n", trim: true) |> Enum.map(&String.trim/1)
  end

  # precommit: the changes the commit being made touches, else the ones the
  # branch's commits name, merged lane commits included; prepush and land:
  # the changes the diff touches and the ones the range's trailers name.
  defp names(root, fork, paths, :all) do
    Enum.uniq(trailers(root, "#{fork}..HEAD") ++ changes_in(root, paths))
  end

  defp names(root, fork, paths, :touched) do
    case changes_in(root, touched(root, paths)) do
      [] -> Enum.uniq(trailers(root, "#{fork}..HEAD"))
      touched -> Enum.uniq(touched)
    end
  end

  # The paths the commit being made changes. During a merge that is the
  # work's diff from the fork, which `Gatehouse.Base` takes with
  # `MERGE_HEAD` as a parent, and each path whose version is neither
  # HEAD's nor `MERGE_HEAD`'s: what the merge brings in from either side
  # is not the commit's own (`coding-loop/FR-246/S5`, `coding-loop/FR-390`,
  # `coding-loop/FR-669`).
  defp touched(root, paths) do
    if merging?(root) do
      theirs = MapSet.new(diff_names(root, "MERGE_HEAD"))
      Enum.uniq(paths ++ Enum.filter(diff_names(root, "HEAD"), &MapSet.member?(theirs, &1)))
    else
      {new, 0} = System.cmd("git", ["ls-files", "--others", "--exclude-standard"], cd: root)
      diff_names(root, "HEAD") ++ String.split(new, "\n", trim: true)
    end
  end

  defp merging?(root) do
    match?(
      {_sha, 0},
      System.cmd("git", ["rev-parse", "--verify", "-q", "MERGE_HEAD"],
        cd: root,
        stderr_to_stdout: true
      )
    )
  end

  defp diff_names(root, ref) do
    {diff, 0} = System.cmd("git", ["diff", "--name-only", ref, "--"], cd: root)
    String.split(diff, "\n", trim: true)
  end

  defp open(root) do
    root
    |> Path.join("openspec/changes/*/rehearsal.txt")
    |> Path.wildcard()
    |> Enum.map(&(&1 |> Path.dirname() |> Path.basename()))
    |> Enum.reject(&(&1 == "archive"))
  end

  # The older trees a named change's record may hold besides this one. At
  # `--scope all`, with every accounting edit committed under a change, a
  # change may hold the tree where it landed: the first-parent commit of
  # the range that brings in its newest own commit (one its trailer names or
  # whose paths touch its directory). A change none of whose own commits
  # touches an accounting file may also hold the tree of its newest own
  # commit. A later commit of another change then leaves its record current.
  defp demand(root, fork, names, :all) do
    dirty = touched(root, [])
    commits = if Enum.any?(dirty, &accounting?/1), do: [], else: commits(root, "#{fork}..HEAD")

    if commits == [] or Enum.any?(commits, &orphan?(root, &1)) do
      %{}
    else
      landing = landing(root, fork)
      dirty_names = for "openspec/changes/" <> rest <- dirty, do: hd(String.split(rest, "/"))

      for name <- names,
          name not in dirty_names,
          [newest | _] = own <- [Enum.filter(commits, &own?(&1, name))],
          into: %{} do
        {_index, landed} =
          own |> Enum.map(&Map.get(landing, &1.sha, {-1, nil})) |> Enum.max()

        accounting? = Enum.any?(own, &Enum.any?(&1.paths, fn path -> accounting?(path) end))
        trees = [landed | if(accounting?, do: [], else: [newest.sha])]
        {name, for(sha <- trees, sha != nil, tree = lib_at(root, sha), tree != nil, do: tree)}
      end
    end
  end

  defp demand(_root, _fork, _names, :touched), do: %{}

  # An accounting commit that names no change by trailer or directory.
  defp orphan?(root, commit),
    do:
      Enum.any?(commit.paths, &accounting?/1) and commit.changes == [] and
        changes_in(root, commit.paths) == []

  defp own?(commit, name),
    do:
      name in commit.changes or
        Enum.any?(commit.paths, &String.starts_with?(&1, "openspec/changes/#{name}/"))

  # Each commit of `fork..HEAD` mapped to the first-parent commit that
  # brings it in, with that commit's place on the first-parent line.
  defp landing(root, fork) do
    {line, 0} =
      System.cmd("git", ["rev-list", "--first-parent", "--parents", "--reverse", "#{fork}..HEAD"],
        cd: root
      )

    line
    |> String.split("\n", trim: true)
    |> Enum.with_index()
    |> Enum.reduce(%{}, fn {entry, index}, acc ->
      brought =
        case String.split(entry, " ") do
          [sha, first, _second | _] ->
            {log, 0} = System.cmd("git", ["rev-list", "#{first}..#{sha}"], cd: root)
            String.split(log, "\n", trim: true)

          [sha | _] ->
            [sha]
        end

      sha = entry |> String.split(" ") |> hd()
      Enum.reduce(brought, acc, &Map.put_new(&2, &1, {index, sha}))
    end)
  end

  # The commits of `range`, merges aside, newest first, each with its
  # `Change:` trailers and the paths it touches.
  defp commits(root, range) do
    {log, 0} =
      System.cmd(
        "git",
        [
          "log",
          "--no-merges",
          "--no-renames",
          "--name-only",
          "--format=%x1e%H%x1f%(trailers:key=Change,valueonly,separator=%x1f)",
          range
        ],
        cd: root
      )

    for record <- String.split(log, "\x1e", trim: true),
        [header | paths] = String.split(record, "\n", trim: true) do
      [sha | changes] = header |> String.split("\x1f", trim: true) |> Enum.map(&String.trim/1)
      %{sha: sha, changes: Enum.reject(changes, &(&1 == "")), paths: paths}
    end
  end

  defp lib_at(root, sha) do
    case System.cmd("git", ["rev-parse", "--verify", "-q", "#{sha}:#{@lib}"],
           cd: root,
           stderr_to_stdout: true
         ) do
      {tree, 0} -> String.trim(tree)
      _missing -> nil
    end
  end

  defp verdict(_root, [], _at),
    do:
      {:error,
       "the diff changes the loop's accounting under #{@loop} and names no change: " <>
         "give the commit a `Change:` trailer and run mix lagrange.loop rehearse CHANGE"}

  # A name whose change directory is gone and was not archived (a change the
  # diff deleted) has nothing to rehearse, as in `pending/2`.
  defp verdict(root, names, at) do
    tree = tree(root)

    case Enum.reject(names, &(gone?(root, &1) or current?(root, &1, tree, at))) do
      [] ->
        {:ok, nil}

      stale ->
        case {stale, borrowed(root, tree)} do
          {_stale, [from | _]} ->
            {:ok, "rehearsal of tree #{tree} recorded by change #{from} (coding-loop/FR-1497)"}

          {stale, []} ->
            stale_error(root, stale, tree)
        end
    end
  end

  defp current?(_root, _name, nil, _at), do: false

  defp current?(root, name, tree, at),
    do: recorded(root, name) in [tree | Map.get(at, name, [])]

  defp stale_error(root, stale, tree) do
    {:error,
     Enum.map_join(stale, "\n", fn name ->
       "openspec/changes/#{name}/rehearsal.txt is missing or rehearsed another tree of " <>
         "#{@lib} than #{tree}: run mix lagrange.loop rehearse #{name}" <>
         last_outcome(root, name)
     end)}
  end

  defp borrowed(_root, nil), do: []

  defp borrowed(root, tree) do
    root
    |> Gatehouse.SourceRules.listed("openspec/changes/**/rehearsal.txt", excluded: true)
    |> Enum.filter(&(record_tree(Path.join(root, &1)) == tree))
    |> Enum.map(
      &(&1
        |> Path.dirname()
        |> Path.basename()
        |> String.replace(~r/^\d{4}-\d\d-\d\d-/, ""))
    )
    |> Enum.sort()
  end

  defp record_tree(path) do
    with {:ok, text} <- File.read(path),
         [_, tree] <- Regex.run(~r/^tree: (\S+)/m, text),
         do: tree,
         else: (_ -> nil)
  end

  # The one base note over the open changes other than `own` whose record
  # names another tree, or `nil` (`coding-loop/FR-390`).
  defp base_note(root, own) do
    tree = tree(root)

    case Enum.reject(open(root) -- own, &(tree == nil or recorded(root, &1) == tree)) do
      [] ->
        nil

      others ->
        "loop.rehearsal: base note (coding-loop/FR-390): #{length(others)} other open changes " <>
          "hold a record of another tree of #{@lib} than #{tree}, which fails no lane: " <>
          Enum.join(Enum.sort(others), ", ") <>
          "; refresh them on the base with `mix lagrange.loop rehearse --stale`."
    end
  end

  defp gone?(root, name) do
    not File.dir?(Path.join(root, "openspec/changes/#{name}")) and
      Path.wildcard(Path.join(root, "openspec/changes/archive/????-??-??-#{name}")) == []
  end

  # A record whose rehearsal did not converge says so: inside the host
  # prepush the derive phase rehearsed it already (`coding-loop/FR-390`).
  defp last_outcome(root, name) do
    case recorded(root, name, "outcome") do
      outcome when outcome in [nil, "converged"] -> ""
      outcome -> " (its last rehearsal: #{outcome})"
    end
  end

  defp recorded(root, name, field \\ "tree") do
    prefix = field <> ": "

    archived =
      root
      |> Path.join("openspec/changes/archive/????-??-??-#{name}/rehearsal.txt")
      |> Path.wildcard()
      |> Enum.sort(:desc)

    [Path.join(root, "openspec/changes/#{name}/rehearsal.txt") | archived]
    |> Enum.find_value(fn path ->
      with {:ok, text} <- File.read(path) do
        Enum.find_value(String.split(text, "\n"), fn line ->
          if String.starts_with?(line, prefix),
            do: line |> String.replace_prefix(prefix, "") |> String.trim()
        end)
      else
        _missing -> nil
      end
    end)
  end
end
