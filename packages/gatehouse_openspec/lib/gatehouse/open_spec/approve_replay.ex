defmodule Gatehouse.OpenSpec.ApproveReplay do
  @moduledoc """
  The read-only paths an approval wrote (`verification/FR-9139`): a path
  under an open change's directory that every commit changing it since the
  fork leaves exactly as `Gatehouse.OpenSpec.Approve` writes it, replayed
  over a copy of that commit's parent.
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
    tmp = Path.join(System.tmp_dir!(), "gatehouse-approve-#{System.unique_integer([:positive])}")

    try do
      with {:ok, out} <-
             git(root, ["diff-tree", "-r", "--no-renames", "--name-only", "#{sha}^", sha]),
           touched = String.split(out, "\n", trim: true),
           [_ | _] = names <- touched |> Enum.map(&change(&1, changes)) |> Enum.filter(& &1),
           :ok <- parent_tree(root, sha, tmp),
           {:ok, _} <-
             Approve.approve(tmp, Enum.uniq(names),
               by: :person,
               actor: :person,
               person: "replay",
               reapprove: true
             ) do
        for path <- touched, change(path, changes), same?(root, sha, path, tmp), do: path
      else
        _ -> []
      end
    rescue
      _ -> []
    after
      File.rm_rf(tmp)
    end
  end

  defp parent_tree(root, sha, tmp) do
    File.mkdir_p!(tmp)
    tar = Path.join(tmp, "parent.tar")

    with {:ok, _} <- git(root, ["archive", "--format=tar", "-o", tar, "#{sha}^"]),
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
