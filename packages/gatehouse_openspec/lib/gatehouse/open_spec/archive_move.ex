defmodule Gatehouse.OpenSpec.ArchiveMove do
  @moduledoc """
  The read-only paths an archive wrote (`verification/FR-9155`): a change's
  files moved unchanged from `<changes>/C/` to
  `<changes>/archive/<date>-C/`, and the living specs as
  `Gatehouse.OpenSpec.Archive` writes them archiving `C` over the base. A
  path only an archive commit since the fork changed, or only the archive
  the working tree holds over HEAD, passes when it is exactly the archive
  replayed on its parent (`verification/FR-9202`).
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.{Archive, Tree}

  @dated ~r/\A\d{4}-\d{2}-\d{2}-(.+)\z/

  @doc """
  The paths among `paths`, relative to `root`, that archiving the changes
  the working tree moved since the commit `fork` wrote.
  """
  @spec written(Path.t(), String.t(), [String.t()]) :: [String.t()]
  def written(root, fork, paths) do
    spec_root = Gatehouse.OpenSpec.settings(root)[:root]
    changes = Tree.changes_dir(spec_root)

    staged =
      case moves(root, fork, changes) do
        [] ->
          []

        moves ->
          moved = moved(root, fork, changes, moves, paths)
          specs = Enum.filter(paths -- moved, &String.starts_with?(&1, spec_root <> "/specs/"))
          moved ++ synced(root, fork, spec_root, moves, specs)
      end

    staged ++ committed(root, fork, spec_root, changes, paths -- staged)
  end

  defp committed(_root, _fork, _spec_root, _changes, []), do: []

  defp committed(root, fork, spec_root, changes, paths) do
    by_path = commits_by_path(root, fork, paths)
    dirty = dirty(root, paths)

    staged =
      {"HEAD", for({source, _} <- moves(root, "HEAD", changes), do: Path.basename(source)),
       for(p <- paths, by_path[p] == nil, do: p), &File.read(Path.join(root, &1))}

    commits =
      for {sha, archived} <- archive_commits(root, fork, changes),
          do:
            {sha <> "^", archived, for(p <- paths, by_path[p] == [sha], p not in dirty, do: p),
             &blob(root, sha, &1)}

    for {parent, archived, mine, read} <- [staged | commits],
        archived != [] and mine != [],
        path <- replayed(root, parent, spec_root, changes, archived, mine, read),
        do: path
  end

  defp archive_commits(root, fork, changes) do
    case git(root, log(fork, ["--diff-filter=D", "--", changes])) do
      {:ok, out} ->
        for {sha, files} <- commits(out),
            archived =
              for(
                f <- files,
                [c | _] <- [Path.split(String.replace_prefix(f, changes <> "/", ""))],
                c != "archive",
                uniq: true,
                do: c
              ),
            archived != [],
            do: {sha, archived}

      :error ->
        []
    end
  end

  defp commits_by_path(root, fork, paths) do
    case git(root, log(fork, ["--" | paths])) do
      {:ok, out} ->
        for {sha, files} <- commits(out), f <- files, reduce: %{} do
          acc -> Map.update(acc, f, [sha], &[sha | &1])
        end

      :error ->
        %{}
    end
  end

  defp log(fork, rest),
    do: [
      "log",
      "--first-parent",
      "--no-renames",
      "--format=%x01%H",
      "--name-only",
      "#{fork}..HEAD" | rest
    ]

  defp commits(out) do
    for chunk <- String.split(out, <<1>>, trim: true),
        [sha | files] = String.split(chunk, "\n", trim: true),
        do: {sha, files}
  end

  defp dirty(root, paths) do
    case git(root, ["status", "--porcelain", "--no-renames", "--" | paths]) do
      {:ok, out} ->
        for line <- String.split(out, "\n", trim: true), do: String.slice(line, 3..-1//1)

      :error ->
        paths
    end
  end

  defp replayed(root, parent, spec_root, changes, archived, paths, read) do
    tmp = Gatehouse.TempPath.path("gatehouse-archive")

    try do
      with :ok <- base_tree(root, parent, spec_root, tmp),
           true <-
             archived
             |> Enum.with_index(1)
             |> Enum.all?(fn {change, n} -> archive(tmp, change, n, length(archived)) == :ok end),
           :ok <- Archive.records(tmp) do
        Enum.filter(paths, &(read.(&1) == File.read(replay_path(tmp, changes, &1))))
      else
        _ -> []
      end
    rescue
      _ -> []
    after
      File.rm_rf(tmp)
    end
  end

  defp blob(root, sha, path) do
    case git(root, ["cat-file", "-e", "#{sha}:./#{path}"]) do
      {:ok, _} ->
        {out, 0} = System.cmd("git", ["show", "#{sha}:./#{path}"], cd: root)
        {:ok, out}

      :error ->
        {:error, :enoent}
    end
  end

  defp replay_path(tmp, changes, path) do
    with rest when is_binary(rest) <- below(path, Path.join(changes, "archive")),
         [name | tail] when tail != [] <- Path.split(rest),
         [_, change] <- Regex.run(@dated, name),
         [dir | _] <- Path.wildcard(Path.join([tmp, changes, "archive", "*-" <> change])) do
      Path.join([dir | tail])
    else
      _ -> Path.join(tmp, path)
    end
  end

  defp moves(root, fork, changes) do
    archive = Path.join(changes, "archive")
    at_fork = MapSet.new(names(root, fork, changes))
    archived_at_fork = MapSet.new(names(root, fork, archive))

    for name <- ls(Path.join(root, archive)),
        [_, change] <- [Regex.run(@dated, name)],
        change in at_fork,
        name not in archived_at_fork,
        not File.exists?(Path.join([root, changes, change])),
        do: {Path.join(changes, change), Path.join(archive, name)}
  end

  # The paths whose blob at `fork` is the one at the other end of their move.
  defp moved(root, fork, changes, moves, paths) do
    pairs = for path <- paths, pair = pair(moves, path), do: {path, pair}
    held = blobs(root, fork, changes)
    now = hashes(root, for({_, {_, new}} <- pairs, uniq: true, do: new))
    for {path, {old, new}} <- pairs, blob = held[old], now[new] == blob, do: path
  end

  defp pair(moves, path) do
    Enum.find_value(moves, fn {source, dir} ->
      cond do
        rest = below(path, source) -> {path, Path.join(dir, rest)}
        rest = below(path, dir) -> {Path.join(source, rest), path}
        true -> nil
      end
    end)
  end

  defp blobs(root, fork, dir) do
    case git(root, ["ls-tree", "-r", "-z", fork, "--", dir <> "/"]) do
      {:ok, out} ->
        for row <- String.split(out, <<0>>, trim: true),
            [meta, path] = String.split(row, "\t", parts: 2),
            into: %{},
            do: {path, meta |> String.split() |> List.last()}

      :error ->
        %{}
    end
  end

  defp hashes(root, paths) do
    for chunk <-
          paths |> Enum.filter(&File.regular?(Path.join(root, &1))) |> Enum.chunk_every(500),
        {:ok, out} <- [git(root, ["hash-object", "--" | chunk])],
        pair <- Enum.zip(chunk, String.split(out, "\n")),
        into: %{},
        do: pair
  end

  defp below(path, dir) do
    if String.starts_with?(path, dir <> "/"), do: String.replace_prefix(path, dir <> "/", "")
  end

  defp synced(_root, _fork, _spec_root, _moves, []), do: []

  defp synced(root, fork, spec_root, moves, paths) do
    tmp = Gatehouse.TempPath.path("gatehouse-archive")

    try do
      with :ok <- base_tree(root, fork, spec_root, tmp),
           :ok <- replay(root, tmp, moves) do
        for path <- paths,
            File.read(Path.join(root, path)) == File.read(Path.join(tmp, path)),
            do: path
      else
        _ -> []
      end
    rescue
      _ -> []
    after
      File.rm_rf(tmp)
    end
  end

  defp base_tree(root, fork, spec_root, tmp) do
    File.mkdir_p!(tmp)
    tar = Path.join(tmp, "base.tar")
    config = Gatehouse.Config.path(root)

    with {:ok, _} <-
           git(root, [
             "archive",
             "--format=tar",
             "--prefix=#{spec_root}/",
             "-o",
             tar,
             "#{fork}:./#{spec_root}"
           ]),
         {_, 0} <- System.cmd("tar", ["-xf", tar, "-C", tmp], stderr_to_stdout: true) do
      File.rm!(tar)
      File.cp!(config, Path.join(tmp, Path.basename(config)))
    else
      _ -> :error
    end
  end

  defp replay(root, tmp, moves) do
    moves
    |> Enum.sort_by(&elem(&1, 1))
    |> Enum.with_index(1)
    |> Enum.reduce_while(:ok, fn {{source, dir}, n}, :ok ->
      File.rm_rf!(Path.join(tmp, source))
      File.cp_r!(Path.join(root, dir), Path.join(tmp, source))

      case archive(tmp, Path.basename(source), n, length(moves)) do
        :ok -> {:cont, :ok}
        {:error, _} -> {:halt, :error}
      end
    end)
    |> then(&if(&1 == :ok, do: Archive.records(tmp), else: &1))
  end

  # Says which archive it replays: a step silent past its bound is stopped as hung.
  defp archive(tmp, change, n, total) do
    Mix.shell().info("replaying the archive of #{change}, #{n} of #{total}")
    Archive.run(tmp, change, validate: false, promote: false, records: false)
  end

  defp names(root, fork, dir) do
    case git(root, ["ls-tree", "--name-only", "#{fork}:./#{dir}"]) do
      {:ok, out} -> String.split(out, "\n", trim: true)
      :error -> []
    end
  end

  defp ls(dir) do
    case File.ls(dir) do
      {:ok, names} -> names
      {:error, _} -> []
    end
  end

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      _ -> :error
    end
  end
end
