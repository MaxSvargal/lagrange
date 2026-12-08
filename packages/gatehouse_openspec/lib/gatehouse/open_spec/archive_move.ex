defmodule Gatehouse.OpenSpec.ArchiveMove do
  @moduledoc """
  The read-only paths an archive wrote (`verification/FR-9138`): a change's
  files moved unchanged from `<changes>/C/` to
  `<changes>/archive/<date>-C/`, and the living specs as
  `Gatehouse.OpenSpec.Archive` writes them archiving `C` over the base.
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

    case moves(root, fork, Tree.changes_dir(spec_root)) do
      [] ->
        []

      moves ->
        moved = Enum.filter(paths, &moved?(root, fork, moves, &1))
        specs = Enum.filter(paths -- moved, &String.starts_with?(&1, spec_root <> "/specs/"))
        moved ++ synced(root, fork, spec_root, moves, specs)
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

  defp moved?(root, fork, moves, path) do
    Enum.any?(moves, fn {source, dir} ->
      cond do
        rest = below(path, source) -> same?(root, fork, path, Path.join(dir, rest))
        rest = below(path, dir) -> same?(root, fork, Path.join(source, rest), path)
        true -> false
      end
    end)
  end

  defp below(path, dir) do
    if String.starts_with?(path, dir <> "/"), do: String.replace_prefix(path, dir <> "/", "")
  end

  defp same?(root, fork, held, moved) do
    with {:ok, blob} <- git(root, ["rev-parse", "--verify", "-q", "#{fork}:./#{held}"]),
         true <- File.regular?(Path.join(root, moved)),
         {:ok, ^blob} <- git(root, ["hash-object", "--", moved]) do
      true
    else
      _ -> false
    end
  end

  defp synced(_root, _fork, _spec_root, _moves, []), do: []

  defp synced(root, fork, spec_root, moves, paths) do
    tmp = Path.join(System.tmp_dir!(), "gatehouse-archive-#{System.unique_integer([:positive])}")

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
    |> Enum.reduce_while(:ok, fn {source, dir}, :ok ->
      File.rm_rf!(Path.join(tmp, source))
      File.cp_r!(Path.join(root, dir), Path.join(tmp, source))

      case Archive.run(tmp, Path.basename(source), validate: false) do
        :ok -> {:cont, :ok}
        {:error, _} -> {:halt, :error}
      end
    end)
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
