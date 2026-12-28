defmodule Gatehouse.Worktrees do
  @moduledoc """
  Which linked worktrees are finished (`testing/FR-1060`): the base holds
  their work and git sees them clean. The base is the remote-tracking ref
  of the base branch (its upstream, else `origin/<branch>`) when one exists,
  else the local branch. A slot of a loop's pool (a sibling file `POOL`) is never
  finished (`coding-loop/FR-12300`). `plan/1` judges each worktree of the
  repository around `root`; `remove/2` takes one away with `git worktree
  remove` and `git branch -d`, never `--force` and never `-D`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Base, Config, WorktreeRemoval}

  @type entry :: %{
          path: Path.t(),
          branch: String.t() | nil,
          verdict: :remove | {:keep, String.t()}
        }

  @doc "Every worktree under the repository of `root`, each with the verdict to remove it or the reason to keep it."
  @spec plan(Path.t()) :: [entry()]
  def plan(root) do
    base = tracking(root, Base.ref(root))
    current = toplevel(root)

    [main | linked] = listing(root)

    kept = %{path: main.path, branch: main.branch, verdict: {:keep, "the main checkout"}}
    [kept | Enum.map(linked, &judge(root, base, current, &1))]
  end

  @doc "The main checkout's path of the repository of `root`."
  @spec main(Path.t()) :: Path.t()
  def main(root), do: root |> listing() |> hd() |> Map.fetch!(:path)

  @doc """
  Removes the worktree and its branch; `{:refused, message}` when git will
  not. The per-account build copies under it (`_build/as-USER`), which its
  own account may not delete, go first, each as its account through
  `Gatehouse.WorktreeRemoval.clear/2` (`landing/FR-007`); `removal` holds
  that function's options.
  """
  @spec remove(Path.t(), entry(), keyword()) ::
          {:ok, :branch_deleted | :branch_kept} | {:refused, String.t()}
  def remove(root, %{path: path, branch: branch}, removal \\ []) do
    copies = for "as-" <> user <- build_dirs(path), do: user
    cfg = Keyword.merge(Application.get_env(:gatehouse, :worktree_removal, []), removal)
    cfg = Keyword.update(cfg, :accounts, copies, &(&1 ++ copies))

    with :ok <- WorktreeRemoval.clear(path, cfg),
         {_out, 0} <- git(root, ["worktree", "remove", path]) do
      {:ok, delete_branch(main(root), branch)}
    else
      {:error, files} ->
        {:refused, "files of other accounts: " <> Enum.map_join(files, ", ", &elem(&1, 0))}

      {out, _} ->
        {:refused, String.trim(out)}
    end
  end

  defp build_dirs(path) do
    case File.ls(Path.join(path, "_build")) do
      {:ok, names} -> names
      {:error, _} -> []
    end
  end

  defp delete_branch(_main, nil), do: :branch_kept

  defp delete_branch(main, branch) do
    case git(main, ["branch", "-d", branch]) do
      {_out, 0} -> :branch_deleted
      {_out, _} -> :branch_kept
    end
  end

  defp listing(root) do
    {out, 0} = git(root, ["worktree", "list", "--porcelain"])

    for block <- String.split(out, "\n\n", trim: true) do
      lines = String.split(block, "\n", trim: true)
      field = fn key -> Enum.find_value(lines, &(String.starts_with?(&1, key) && &1)) end

      %{
        path: String.replace_prefix(field.("worktree "), "worktree ", ""),
        head: String.replace_prefix(field.("HEAD ") || "", "HEAD ", ""),
        branch: branch(field.("branch ")),
        locked: field.("locked") != nil,
        prunable: field.("prunable") != nil
      }
    end
  end

  defp branch("branch refs/heads/" <> branch), do: branch
  defp branch(_detached), do: nil

  defp tracking(root, base) do
    [base <> "@{upstream}", "refs/remotes/origin/" <> base]
    |> Enum.find_value(base, fn ref ->
      match?({_, 0}, git(root, ["rev-parse", "--verify", "-q", ref <> "^{commit}"])) && ref
    end)
  end

  defp judge(root, base, current, wt) do
    verdict =
      cond do
        wt.path == current ->
          {:keep, "the current directory"}

        wt.locked ->
          {:keep, "locked"}

        File.exists?(Path.join(Path.dirname(wt.path), "POOL")) ->
          {:keep, "a slot of a loop's pool"}

        wt.prunable or not File.dir?(wt.path) ->
          {:keep, "its directory is gone"}

        true ->
          held_and_clean(root, base, wt)
      end

    %{path: wt.path, branch: wt.branch, verdict: verdict}
  end

  defp held_and_clean(root, base, wt) do
    case held(root, base, wt.head) do
      :held -> clean(wt.path)
      {:no_work, reason} -> {:keep, reason}
    end
  end

  defp held(root, base, head) do
    ancestor? = elem(git(root, ["merge-base", "--is-ancestor", head, base]), 1) == 0

    cond do
      ancestor? and on_first_parent?(root, base, head) -> {:no_work, "no work of its own yet"}
      ancestor? -> :held
      cherried?(root, base, head) -> :held
      true -> {:no_work, "not on the base"}
    end
  end

  defp on_first_parent?(root, base, head) do
    {out, 0} = git(root, ["rev-list", "--first-parent", base])
    head in String.split(out, "\n", trim: true)
  end

  defp cherried?(root, base, head) do
    case git(root, ["cherry", base, head]) do
      {out, 0} ->
        marks = out |> String.split("\n", trim: true) |> Enum.map(&String.first/1)
        "-" in marks and "+" not in marks

      _ ->
        false
    end
  end

  defp clean(path) do
    case git(path, ["status", "--porcelain"]) do
      {"", 0} ->
        :remove

      {out, 0} ->
        files = out |> String.split("\n", trim: true) |> Enum.map(&String.slice(&1, 3..-1//1))
        {:keep, "unclean: " <> Enum.join(files, ", ")}

      {_out, _} ->
        {:keep, "unclean: git cannot read its status"}
    end
  end

  defp toplevel(root) do
    case git(root, ["rev-parse", "--show-toplevel"]) do
      {out, 0} -> String.trim(out)
      _ -> root
    end
  end

  defp git(dir, args),
    do: System.cmd(Config.override(:git) || "git", args, cd: dir, stderr_to_stdout: true)
end
