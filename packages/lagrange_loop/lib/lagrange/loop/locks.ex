defmodule Lagrange.Loop.Locks do
  @moduledoc """
  The locks a change's contract implies (`coding-loop/FR-016`, after
  `verification/FR-1025`): `shape:<Module>` for each resource listed
  `modified` or `removed`, and `exclusive` for a change whose metadata
  reads `exclusive: true`. A contract takes no run-wide `migration` lock
  (`coding-loop/FR-10154`): the serial landing orders migrations. A lane's
  claim adds `path:` and `req:` locks derived from the change
  (`coding-loop/FR-402`). Two lock sets
  conflict on a shared lock, two `path:` locks when one path is a prefix
  of the other, and `exclusive` with any live loop.
  """
  @moduledoc tier: :internal

  @type lock :: String.t()

  # The parts of a change directory a task names relative to it.
  @change_parts MapSet.new(~w(scr specs proposed notes contract))

  @doc "The locks of a contract's `keys` and the change's `exclusive:` flag."
  @spec of(map() | nil, boolean()) :: [lock()]
  def of(keys, exclusive? \\ false) do
    resources = resources(keys)

    shapes =
      for %{"module" => mod, "operation" => op} <- resources,
          op in ["modified", "removed"],
          do: "shape:" <> mod

    exclusive = if exclusive?, do: ["exclusive"], else: []
    Enum.uniq(shapes ++ exclusive)
  end

  @doc "The locks of the change at `dir` (relative to `root`), from its contract and metadata."
  @spec of_change(Path.t(), map(), keyword()) :: [lock()]
  def of_change(root, change, settings) do
    exclusive? = Gatehouse.OpenSpec.Metadata.text(change.metadata, "exclusive") == "true"
    of(contract_keys(root, change.dir, settings), exclusive?)
  end

  @doc "The keys of the change's contract, or of its proposed contract, or `nil`."
  @spec contract_keys(Path.t(), Path.t(), keyword()) :: map() | nil
  def contract_keys(root, dir, settings) do
    ["contract.yaml" | List.wrap(settings[:proposed_contract])]
    |> Enum.map(&Path.join([root, dir, &1]))
    |> Enum.find_value(fn path ->
      with {:ok, text} <- File.read(path),
           {:ok, %{keys: keys}} <- Gatehouse.OpenSpec.Contract.parse(text) do
        keys
      else
        _ -> nil
      end
    end)
  end

  @doc "The resources a contract's `keys` list, each a map with `module` and `operation`."
  @spec resources(map() | nil) :: [map()]
  def resources(%{"resources" => list}) when is_list(list),
    do: for(%{"module" => m} = r <- list, is_binary(m), do: Map.put_new(r, "operation", nil))

  def resources(_), do: []

  @doc """
  The first conflict between `locks` and the `held` ones, `{lock, holder}`,
  or `nil`. `held` is a list of `{holder, locks}`.
  """
  @spec conflict([lock()], [{term(), [lock()]}]) :: {lock(), term()} | nil
  def conflict(locks, held) do
    Enum.find_value(held, fn {holder, theirs} ->
      cond do
        "exclusive" in theirs -> {"exclusive", holder}
        "exclusive" in locks -> {"exclusive", holder}
        lock = Enum.find(locks, &(&1 in theirs)) -> {lock, holder}
        overlap = overlap(locks, theirs) -> {overlap, holder}
        true -> nil
      end
    end)
  end

  @doc "Whether a landing's diff `paths` touch one of the `migration_paths` prefixes."
  @spec migrates?([Path.t()], [Path.t()]) :: boolean()
  def migrates?(paths, migration_paths) do
    Enum.any?(paths, fn path ->
      Enum.any?(migration_paths, fn prefix ->
        path == prefix or String.starts_with?(path, String.trim_trailing(prefix, "/") <> "/") or
          String.contains?(path, "/" <> String.trim_trailing(prefix, "/") <> "/")
      end)
    end)
  end

  @doc """
  The claim of `change` under `root` (`coding-loop/FR-402`): its contract's
  locks, a `path:` lock
  for each path its open tasks name, a `path:` lock for the tree of each
  contract app of an open task that names none, and a `req:` lock for each
  requirement its spec deltas modify, remove or rename. Added
  requirements are not claimed: `id_next` reserves them. A file whose
  `git check-attr merge` is `union` gets no `path:` lock: two branches
  that append to it merge without a conflict (`coding-loop/FR-2050`). A
  glob claims its directory, and a path whose first segment is a part of
  the change's directory and no root entry claims the change's own file (`coding-loop/FR-10153`).
  A directory the change also names files under claims only those files,
  a top- or second-level directory (`lib/`, `test/support/`) or a glob
  under one claims nothing else, and a file matching a glob of
  `loop: [shared_paths:]` (a registry many changes append to) gets no
  `path:` lock: the landing's merge joins concurrent edits and returns a
  real conflict to the later run. A path under a glob of
  `loop: [exclusive_paths:]` (migrations, `mix.lock`) claims that
  exclusive path whatever else narrows the claim.
  """
  @spec claim(Path.t(), String.t()) :: [lock()]
  def claim(root, change), do: root |> claims([change]) |> Map.fetch!(change)

  @doc "`claim/2` of each of `changes`, with one `git check-attr` call for all of them."
  @spec claims(Path.t(), [String.t()]) :: %{String.t() => [lock()]}
  def claims(root, changes) do
    config = Lagrange.Loop.Config.load(root)
    exclusive = expand(root, config[:exclusive_paths] || [])
    entries = ls(root)
    named = Map.new(changes, &{&1, named(root, &1, entries, exclusive)})
    unioned = named |> Map.values() |> Enum.concat() |> Enum.uniq() |> then(&union(root, &1))
    unioned = MapSet.new((unioned ++ expand(root, config[:shared_paths] || [])) -- exclusive)
    settings = Gatehouse.OpenSpec.settings(root)

    Map.new(named, fn {change, paths} ->
      paths = for path <- paths, path not in unioned, do: "path:" <> path

      {change,
       Enum.uniq(paths ++ requirements(root, change) ++ contract_locks(root, change, settings))}
    end)
  end

  defp named(root, change, entries, exclusive) do
    own = MapSet.union(@change_parts, ls(Path.join([root, "openspec", "changes", change])))

    paths =
      for task <- Lagrange.Loop.Tasks.open(root, change),
          path <- targets(root, task, &resolve(&1, change, entries, own), exclusive),
          uniq: true,
          do: path

    Enum.reject(paths, fn dir -> Enum.any?(paths, &prefix?(&1, dir)) end)
  end

  defp targets(root, task, resolve, exclusive) do
    case written(task, exclusive) do
      [] ->
        app_trees(root, task.apps)

      written ->
        for path <- written,
            resolved = resolve.(path),
            resolved != "",
            target <- narrow(root, path, resolved, exclusive),
            do: target
    end
  end

  # A path under an exclusive one claims the exclusive path; a top- or
  # second-level directory claims only the exclusive paths under it.
  defp narrow(root, path, resolved, exclusive) do
    cond do
      held = Enum.find(exclusive, &(&1 == resolved or prefix?(resolved, &1))) ->
        [held]

      length(Path.split(resolved)) <= 2 and dir?(root, path, resolved) ->
        Enum.filter(exclusive, &prefix?(&1, resolved))

      true ->
        [resolved]
    end
  end

  defp dir?(root, path, resolved),
    do:
      String.ends_with?(path, "/") or String.contains?(path, ["*", "?", "["]) or
        File.dir?(Path.join(root, resolved))

  # The repository paths of `globs`; a glob without a wildcard counts before its path exists.
  defp expand(root, globs) do
    for glob <- globs,
        path <-
          if(String.contains?(glob, ["*", "?", "[", "{"]),
            do: Enum.map(Path.wildcard(Path.join(root, glob)), &Path.relative_to(&1, root)),
            else: [glob]
          ),
        uniq: true,
        do: path
  end

  # `coding-loop/FR-10153`: a glob locks the directory before its first
  # wildcard, and a path whose first segment is no entry of the repository
  # root but one of the change's own directory (or of `@change_parts`)
  # names a file of the change (`scr/`, `notes/x.md`).
  defp resolve(path, change, entries, own) do
    case path |> Path.split() |> Enum.take_while(&(not String.contains?(&1, ["*", "?", "["]))) do
      [] ->
        ""

      [first | _] = parts ->
        if first in own and first not in entries,
          do: Path.join(["openspec", "changes", change | parts]),
          else: Path.join(parts)
    end
  end

  defp ls(dir) do
    case File.ls(dir) do
      {:ok, names} -> MapSet.new(names)
      {:error, _} -> MapSet.new()
    end
  end

  # The regular files among `paths` whose `merge` attribute is `union`, read
  # with one `git check-attr` call; a directory, a missing file or a failed
  # call keeps its lock.
  defp union(root, paths) do
    files =
      Enum.filter(paths, fn path ->
        Path.type(path) == :relative and ".." not in Path.split(path) and
          File.regular?(Path.join(root, path))
      end)

    with [_ | _] <- files,
         {:ok, out} <-
           Lagrange.Loop.Git.run(root, ["check-attr", "-z", "merge", "--" | files], trim: false) do
      for [path, "merge", "union"] <- out |> String.split("\0") |> Enum.chunk_every(3),
          do: path
    else
      _ -> []
    end
  end

  defp contract_locks(root, change, settings) do
    dir = Path.join(["openspec", "changes", change])
    exclusive = Gatehouse.OpenSpec.Metadata.text(metadata(Path.join(root, dir)), "exclusive")
    of(contract_keys(root, dir, settings), exclusive == "true")
  end

  defp metadata(dir) do
    with {:ok, text} <- File.read(Path.join(dir, ".openspec.yaml")),
         {:ok, metadata} <- Gatehouse.OpenSpec.Metadata.parse(text) do
      metadata
    else
      _ -> %{}
    end
  end

  defp written(task, exclusive),
    do: Enum.filter(task.paths, &(String.contains?(&1, "/") or &1 in exclusive))

  defp app_trees(root, apps) do
    for app <- apps,
        tree <- ["packages/#{app}", "apps/#{app}"],
        File.dir?(Path.join(root, tree)),
        do: tree
  end

  @claimed ~r/^## (?:MODIFIED|REMOVED|RENAMED) Requirements/

  defp requirements(root, change) do
    for spec <-
          Path.wildcard(
            Path.join([root, "openspec", "changes", change, "specs", "**", "spec.md"])
          ),
        section <- spec |> File.read!() |> String.split(~r/^(?=## )/m),
        Regex.match?(@claimed, section),
        [_, id] <- Regex.scan(~r/`([a-z0-9-]+\/FR-\d+)`/, section),
        uniq: true,
        do: "req:" <> id
  end

  defp overlap(locks, theirs) do
    Enum.find_value(locks, fn
      "path:" <> mine ->
        Enum.find_value(theirs, fn
          "path:" <> other ->
            if prefix?(mine, other) or prefix?(other, mine),
              do: "path:#{mine} overlaps path:#{other}"

          _lock ->
            nil
        end)

      _lock ->
        nil
    end)
  end

  defp prefix?(path, of), do: String.starts_with?(path, of <> "/")

  @doc "How `status` names a lock."
  @spec describe(lock()) :: String.t()
  def describe("shape:" <> mod), do: "the shape lock of #{mod}"
  def describe("migration"), do: "the migration lock"
  def describe("exclusive"), do: "an exclusive run"
  def describe("path:" <> path), do: "the path lock of #{path}"
  def describe("req:" <> id), do: "the requirement lock of #{id}"
end
