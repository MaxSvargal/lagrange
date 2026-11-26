defmodule Gatehouse.MergeDrivers.Record do
  @moduledoc """
  The `record` merge driver of a generated record that names, on a
  `tree: HASH` line, the tree of the path its `record-tree` attribute gives
  (`coding-loop/FR-961`). Both sides rewrote the record: the merge keeps the
  side whose record names the merged tree of that path, else ours, which
  names another tree and so stays stale for the record's own check. It
  never leaves a conflict. Uses Elixir's standard library alone, so
  `priv/record_merge.exs` loads it from source in a checkout with no build.
  """
  @moduledoc tier: :internal

  @doc """
  The text of the merged record: `theirs` when it names `merged` and `ours`
  does not, else `ours`. `merged` is the merged tree hash, or `nil` when it
  is not known.
  """
  @spec pick(String.t(), String.t(), String.t() | nil) :: String.t()
  def pick(ours, theirs, merged) do
    if merged != nil and tree(theirs) == merged and tree(ours) != merged,
      do: theirs,
      else: ours
  end

  @doc "The hash of the record's first `tree:` line, or `nil`."
  @spec tree(String.t()) :: String.t() | nil
  def tree(text) do
    Enum.find_value(String.split(text, "\n"), fn
      "tree: " <> hash -> String.trim(hash)
      _line -> nil
    end)
  end

  @doc """
  The tree hash of `path` the merge of `HEAD` and `theirs` gives in the
  checkout at `root`, or `nil` when both sides changed it from the merge
  base or a commit cannot be read.
  """
  @spec merged(Path.t(), String.t(), String.t()) :: String.t() | nil
  def merged(root, theirs, path) do
    with {:ok, base} <- git(root, ["merge-base", "HEAD", theirs]) do
      [b, o, t] = for commit <- [base, "HEAD", theirs], do: subtree(root, commit, path)

      cond do
        o == t -> o
        b == o -> t
        b == t -> o
        true -> nil
      end
    else
      _ -> nil
    end
  end

  @doc """
  Runs the driver on git's `%O %A %B %P` in the checkout at `root` under
  `env`: writes the merged record over `%A` and returns 0. The other side's
  commit is the one `GITHEAD_<sha>` names, which `git merge` sets; under
  any other command the merge keeps ours.
  """
  @spec main([String.t()], Path.t(), %{optional(String.t()) => String.t()}) :: 0
  def main([_base, ours, theirs, path | _], root \\ File.cwd!(), env \\ System.get_env()) do
    merged =
      with {:ok, subtree} <- attribute(root, path),
           [commit] <- for("GITHEAD_" <> sha <- Map.keys(env), do: sha) do
        merged(root, commit, subtree)
      else
        _ -> nil
      end

    File.write!(ours, pick(File.read!(ours), File.read!(theirs), merged))
    0
  end

  defp attribute(root, path) do
    case git(root, ["check-attr", "record-tree", "--", path]) do
      {:ok, line} ->
        case String.split(line, ": record-tree: ") do
          [_, value] when value not in ["unspecified", "set", "unset"] -> {:ok, value}
          _ -> :error
        end

      error ->
        error
    end
  end

  defp subtree(root, commit, path) do
    case git(root, ["rev-parse", "--verify", "-q", "#{commit}:#{path}"]) do
      {:ok, hash} -> hash
      _ -> nil
    end
  end

  defp git(root, args) do
    case System.cmd("git", ["-C", root | args], stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      {out, _} -> {:error, out}
    end
  end
end
