defmodule Gatehouse.Base do
  @moduledoc """
  The base ref every diff check compares against (`verification/FR-1003`):
  `mix gatehouse.run --base REF` when given, else the `base:` setting of
  `.gatehouse.exs`, else `main`. A check compares the working tree, plus
  the files git does not track and does not ignore, with the commit where
  HEAD left the ref (`git merge-base REF HEAD`). Commits the ref gained
  after that are not the work's. When `REF@{upstream}` exists and where
  HEAD left it descends from where HEAD left REF, the diff starts there
  instead, so upstream commits HEAD already holds are not the work's
  whether REF is behind its upstream or diverged from it. When HEAD
  holds both forks and neither descends from the other, the diff starts
  from a merge of the two (the local fork when it conflicts). During a merge,
  HEAD counts `MERGE_HEAD` as its parent, so a merged base's own commits
  are not the work's before the merge commit either.

  When the checkout is on the base branch, or a detached HEAD is the base
  commit, a diff against the base is only what is staged, and the checks
  end `skipped` with `skip/2`'s reason.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Config

  @type change :: {:added | :modified | :deleted, String.t()}

  @doc "The base ref for the project at `root`."
  @spec ref(Path.t()) :: String.t()
  def ref(root \\ Config.root()),
    do: Config.override(:base) || Config.get(:base, nil, root) || "main"

  @doc "Runs `fun` with `ref` as the base a caller named (`--base`); `nil` changes nothing."
  @spec with_ref(String.t() | nil, (-> result)) :: result when result: term()
  def with_ref(nil, fun), do: fun.()

  def with_ref(ref, fun), do: Config.with_override(:base, ref, fun)

  @doc """
  Why a diff check at `root` does not look, or `nil` when it does: `root`
  is no git checkout, the current branch is `ref`, or a detached HEAD is
  the commit `ref` names. A named branch cut from the base and not yet
  committed to is checked.
  """
  @spec skip(Path.t(), String.t()) :: String.t() | nil
  def skip(root, ref) do
    if git(root, ["rev-parse", "--is-inside-work-tree"]) == {:ok, "true"},
      do: on_base(root, ref),
      else: "not a git checkout"
  end

  # Why the checkout is the base itself: the current branch is `ref`, or a
  # detached HEAD is its commit. A named branch cut from the base and not
  # yet committed to is not the base: its first commit is checked.
  defp on_base(root, ref) do
    case git(root, ["rev-parse", "--abbrev-ref", "HEAD"]) do
      {:ok, ^ref} -> "the branch is the base #{ref}"
      {:ok, "HEAD"} -> if same_commit?(root, ref), do: "HEAD is the base #{ref}"
      _other -> nil
    end
  end

  defp same_commit?(root, ref) do
    with {:ok, head} <- git(root, ["rev-parse", "HEAD"]),
         {:ok, base} <- git(root, ["rev-parse", "--verify", "-q", ref <> "^{commit}"]) do
      head == base
    else
      _ -> false
    end
  end

  @doc """
  The files under `root` that differ from where HEAD left `ref`, relative to `root` and
  sorted: what the working tree adds, changes or deletes, with every
  untracked file not ignored as added. A rename is a deletion and an addition.
  """
  @spec changes(Path.t(), String.t()) :: {:ok, [change()]} | {:error, String.t()}
  def changes(root, ref) do
    with {:ok, fork} <- fork(root, ref),
         {:ok, diff} <-
           git(root, ["diff", "--name-status", "--no-renames", "--relative", fork, "--"]),
         {:ok, new} <- git(root, ["ls-files", "--others", "--exclude-standard"]) do
      tracked =
        for line <- String.split(diff, "\n", trim: true),
            [status, path] = String.split(line, "\t", parts: 2),
            do: {kind(status), path}

      untracked = for path <- String.split(new, "\n", trim: true), do: {:added, path}
      {:ok, Enum.sort_by(Enum.uniq(tracked ++ untracked), &elem(&1, 1))}
    end
  end

  defp kind("A" <> _), do: :added
  defp kind("D" <> _), do: :deleted
  defp kind(_status), do: :modified

  @doc """
  The zero-context diff of `paths` under `root` against where HEAD left `ref`, the format
  `Gatehouse.SourceRules.TestHygiene`'s rows read; an untracked file is not
  in it.
  """
  @spec diff(Path.t(), String.t(), [String.t()]) :: {:ok, String.t()} | {:error, String.t()}
  def diff(_root, _ref, []), do: {:ok, ""}

  def diff(root, ref, paths) do
    with {:ok, fork} <- fork(root, ref) do
      git(
        root,
        ["diff", "--unified=0", "--no-color", "--no-ext-diff", "--no-renames", "--relative", fork] ++
          ["--" | paths]
      )
    end
  end

  @doc "The text of `rel` under `root` where HEAD left `ref`, or `:error` when that commit holds none."
  @spec show(Path.t(), String.t(), String.t()) :: {:ok, String.t()} | :error
  def show(root, ref, rel) do
    with {:ok, fork} <- fork(root, ref),
         {text, 0} <-
           System.cmd("git", ["show", "#{fork}:./#{rel}"], cd: root, stderr_to_stdout: true) do
      {:ok, text}
    else
      _missing -> :error
    end
  end

  @doc "The commit where HEAD left `ref`, which every diff against the base starts from."
  @spec fork(Path.t(), String.t()) :: {:ok, String.t()} | {:error, String.t()}
  def fork(root, ref) do
    heads = heads(root)

    with {:ok, _sha} <- git(root, ["rev-parse", "--verify", "-q", ref <> "^{commit}"]),
         {:ok, fork} <- git(root, ["merge-base", ref | heads]) do
      {:ok, nearer(root, ref, heads, fork)}
    else
      {:error, _} ->
        {:error,
         "the base #{ref} is no commit HEAD shares here; name it with `base:` in " <>
           ".gatehouse.exs or `mix gatehouse.run GATE --base REF`"}
    end
  end

  defp heads(root) do
    case git(root, ["rev-parse", "--verify", "-q", "MERGE_HEAD"]) do
      {:ok, _merging} -> ["HEAD", "MERGE_HEAD"]
      {:error, _} -> ["HEAD"]
    end
  end

  defp nearer(root, ref, heads, fork) do
    with {:ok, upstream} <- git(root, ["rev-parse", "--verify", "-q", ref <> "@{upstream}"]),
         {:ok, other} <- git(root, ["merge-base", upstream | heads]) do
      cond do
        ancestor?(root, fork, other) -> other
        ancestor?(root, other, fork) -> fork
        true -> merged(root, fork, other)
      end
    else
      _no_upstream_fork -> fork
    end
  end

  defp ancestor?(root, a, b),
    do: match?({:ok, _}, git(root, ["merge-base", "--is-ancestor", a, b]))

  defp merged(root, fork, other) do
    with {:ok, tree} <- git(root, ["merge-tree", "--write-tree", fork, other]),
         {:ok, commit} <-
           git(root, [
             "-c",
             "user.name=gatehouse",
             "-c",
             "user.email=gatehouse@localhost",
             "commit-tree",
             tree,
             "-p",
             fork,
             "-p",
             other,
             "-m",
             "base"
           ]) do
      commit
    else
      _conflict -> fork
    end
  end

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim_trailing(out)}
      {out, _} -> {:error, "git #{hd(args)} failed: " <> String.trim(out)}
    end
  end
end
