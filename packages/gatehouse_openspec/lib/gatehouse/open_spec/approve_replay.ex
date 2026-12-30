defmodule Gatehouse.OpenSpec.ApproveReplay do
  @moduledoc """
  The read-only paths an approval wrote (`verification/FR-9156`): a path
  under an open change's directory that every commit changing it since the
  fork leaves exactly as `Gatehouse.OpenSpec.Approve` writes it, replayed
  over a copy of that commit's parent, or that the index holds so over HEAD
  (`verification/FR-9170`). A narrowing is replayed as its signer's
  (`verification/FR-1213`), whom the commit's trailers name, or
  GATEHOUSE_NARROWED_BY while that commit is made.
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
      signer = signer(Gatehouse.Config.env("GATEHOUSE_NARROWED_BY"))

      replay(root, "HEAD", names, signer, fn tmp ->
        index = index_copy(root)

        try do
          if index?(root, index, tmp),
            do: for(path <- paths, path in touched, index?(root, index, root, path), do: path),
            else: []
        after
          File.rm(index)
        end
      end)
    else
      _ -> []
    end
  end

  # `git diff` refreshes the index it reads. Refreshed against another tree it stops checking the files staged in
  # the same second by content, and an edit of the same length is hidden from `status` and `add`: compare a copy.
  defp index_copy(root) do
    {:ok, index} = git(root, ~w(rev-parse --git-path index))
    copy = Gatehouse.TempPath.path("gatehouse-approve-index")
    File.cp!(Path.expand(index, root), copy)
    copy
  end

  # Whether the index holds exactly the files of `tree`, or its `path`.
  defp index?(root, index, tree, path \\ ".") do
    at = ["--work-tree=" <> Path.expand(tree)]
    env = [{"GIT_INDEX_FILE", index}]

    git(root, at ++ ["diff", "--name-only", "--", path], env) == {:ok, ""} and
      git(root, at ++ ["ls-files", "--others", "--exclude-standard", "--", path], env) ==
        {:ok, ""}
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
      replay(root, "#{sha}^", names, narrowed_by(root, sha), fn tmp ->
        for path <- touched, change(path, changes), same?(root, sha, path, tmp), do: path
      end)
    else
      _ -> []
    end
  end

  defp narrowed_by(root, sha) do
    keys = "%(trailers:key=Approval-Kind,valueonly)%(trailers:key=Approved-By,valueonly)"

    case git(root, ["log", "-1", "--format=" <> keys, sha]) do
      {:ok, "narrowing\n" <> by} -> signer(by)
      _ -> signer(nil)
    end
  end

  # An orchestrator's is judged under the settings of the tree it is replayed over.
  defp signer("person"), do: [by: :person, narrow: true]
  defp signer("orchestrator"), do: [by: :orchestrator, narrow: true]
  defp signer(_other), do: [by: :person]

  # What `fun` gives for a copy of the tree of `parent` with the changes `names` approved.
  defp replay(root, parent, names, opts, fun) do
    tmp = Gatehouse.TempPath.path("gatehouse-approve")

    try do
      with :ok <- copy(root, parent, tmp),
           {:ok, _} <-
             Approve.approve(
               tmp,
               Enum.uniq(names),
               [actor: :person, person: "replay", reapprove: true] ++ opts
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

  defp git(root, args, env \\ []) do
    case System.cmd("git", args, cd: root, env: env, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      _ -> :error
    end
  end
end
