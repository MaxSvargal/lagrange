defmodule Gatehouse.OpenSpec.ApproveReplay do
  @moduledoc """
  The read-only paths an approval wrote (`verification/FR-9156`): a path
  under an open change's directory that every commit changing it since the
  fork leaves exactly as `Gatehouse.OpenSpec.Approve` writes it, replayed
  over a copy of that commit's parent, or that the index holds so over HEAD
  (`verification/FR-9170`).
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.{Approve, Tree}

  @doc """
  The paths among `paths`, relative to `root`, that approvals between the
  commit `fork` and HEAD wrote and the working tree leaves as committed.
  """
  @spec written(Path.t(), String.t(), [String.t()]) :: [String.t()]
  def written(root, fork, paths) do
    changes = Tree.changes_dir(Gatehouse.OpenSpec.settings(root)[:root])

    held =
      for path <- paths, change(path, changes), into: %{}, do: {path, commits(root, fork, path)}

    replays =
      for sha <- held |> Map.values() |> List.flatten() |> Enum.uniq(),
          into: %{},
          do: {sha, replayed(root, changes, sha)}

    for {path, shas} <- held,
        shas != [],
        clean?(root, path),
        Enum.all?(shas, &(path in replays[&1])),
        do: path
  end

  @doc """
  The paths among `paths`, relative to `root`, of an approval that is staged
  and not committed: all of them, or none unless the index is exactly what
  approving every open change it touches makes of HEAD. None for an `agent`
  or a `runner` (`Gatehouse.Actor.current/0`), who approve nothing. A
  product's own read-only step calls it as `readonly` does.
  """
  @spec staged(Path.t(), [String.t()]) :: [String.t()]
  def staged(root, paths) do
    changes = Tree.changes_dir(Gatehouse.OpenSpec.settings(root)[:root])

    with false <- paths == [] or Gatehouse.Actor.current() in [:agent, :runner],
         {:ok, out} <- git(root, ~w(diff --cached --no-renames --name-only HEAD)),
         [_ | _] = touched <- String.split(out, "\n", trim: true),
         names = Enum.map(touched, &change(&1, changes)),
         true <- Enum.all?(names) do
      replay(root, "HEAD", names, fn tmp ->
        if index?(root, tmp),
          do: for(path <- paths, path in touched, index?(root, root, path), do: path),
          else: []
      end)
    else
      _ -> []
    end
  end

  # Whether the index holds exactly the files of `tree`, or its `path`.
  defp index?(root, tree, path \\ ".") do
    at = ["--work-tree=" <> Path.expand(tree)]

    git(root, at ++ ["diff", "--name-only", "--", path]) == {:ok, ""} and
      git(root, at ++ ["ls-files", "--others", "--exclude-standard", "--", path]) == {:ok, ""}
  end

  defp change(path, changes) do
    with "/" <> rest <- String.replace_prefix(path, changes, ""),
         [name, _] when name != "archive" <- String.split(rest, "/", parts: 2) do
      name
    else
      _ -> nil
    end
  end

  defp commits(root, fork, path) do
    case git(root, ["log", "--format=%H", "#{fork}..HEAD", "--", path]) do
      {:ok, out} -> String.split(out, "\n", trim: true)
      :error -> []
    end
  end

  defp clean?(root, path), do: git(root, ["status", "--porcelain", "--", path]) == {:ok, ""}

  defp replayed(root, changes, sha) do
    with {:ok, out} <-
           git(root, ["diff-tree", "-r", "--no-renames", "--name-only", "#{sha}^", sha]),
         touched = String.split(out, "\n", trim: true),
         [_ | _] = names <- touched |> Enum.map(&change(&1, changes)) |> Enum.filter(& &1) do
      replay(root, "#{sha}^", names, fn tmp ->
        for path <- touched, change(path, changes), same?(root, sha, path, tmp), do: path
      end)
    else
      _ -> []
    end
  end

  # What `fun` gives for a copy of the tree of `parent` with the changes `names` approved.
  defp replay(root, parent, names, fun) do
    tmp = Gatehouse.TempPath.path("gatehouse-approve")

    try do
      with :ok <- copy(root, parent, tmp),
           {:ok, _} <-
             Approve.approve(tmp, Enum.uniq(names),
               by: :person,
               actor: :person,
               person: "replay",
               reapprove: true
             ) do
        fun.(tmp)
      else
        _ -> []
      end
    rescue
      _ -> []
    after
      File.rm_rf(tmp)
    end
  end

  defp copy(root, parent, tmp) do
    File.mkdir_p!(tmp)
    tar = Path.join(tmp, "parent.tar")

    with {:ok, _} <- git(root, ["archive", "--format=tar", "-o", tar, parent]),
         {_, 0} <- System.cmd("tar", ["-xf", tar, "-C", tmp], stderr_to_stdout: true) do
      File.rm!(tar)
    else
      _ -> :error
    end
  end

  defp same?(root, sha, path, tmp) do
    replayed = Path.join(tmp, path)

    case git(root, ["rev-parse", "--verify", "-q", "#{sha}:./#{path}"]) do
      {:ok, blob} ->
        File.regular?(replayed) and git(root, ["hash-object", "--", replayed]) == {:ok, blob}

      :error ->
        not File.exists?(replayed)
    end
  end

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      _ -> :error
    end
  end
end
