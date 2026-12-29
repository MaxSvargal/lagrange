defmodule Gatehouse.OpenSpec.LaneDone do
  @moduledoc """
  Removes a landed lane (`coding-loop/FR-257`): the worktree that
  `Gatehouse.OpenSpec.LaneNew` made for NAME, or the one at a PATH, and its
  branch, only when the branch is an ancestor of the base's mirror ref (`Gatehouse.Base`:
  `origin/main` with no setting, `testing/FR-1556`).
  An unmerged branch is refused with its commits named and nothing removed.
  A worktree with uncommitted or untracked files, as `git status
  --porcelain` lists them, is kept and each path named. `git worktree
  remove` never gets `--force`, so a file that appears between the check and
  the removal ends in git's refusal, never a loss. A lane with neither a
  worktree nor a branch is already removed.
  """

  alias Gatehouse.OpenSpec.LaneNew

  @doc """
  Removes the lane `target` of checkout `root`: a NAME (the worktree
  `LaneNew.default_dir/2` gives and the branch `lane/NAME`) or a PATH (any
  argument with a `/`; its branch is the one checked out there). `:branch`
  names another branch; `:git` another `git` executable. Returns the line
  to print, `{:error, reason}` when nothing was removed.
  """
  @spec done(Path.t(), String.t(), keyword()) :: {:ok, String.t()} | {:error, String.t()}
  def done(root, target, opts \\ []) do
    case remove(root, target, opts) do
      {:ok, dir} -> {:ok, "removed " <> dir}
      {:already_removed, dir, branch} -> {:ok, already(dir, branch)}
      {:error, message} -> {:error, message}
    end
  end

  @doc """
  Removes the lane `target` of checkout `root`, as `done/3` does: `{:ok,
  dir}` once removed, `{:already_removed, dir, branch}` when neither
  exists, `{:error, reason}` when nothing was removed.
  """
  @spec remove(Path.t(), String.t(), keyword()) ::
          {:ok, Path.t()} | {:already_removed, Path.t(), String.t()} | {:error, String.t()}
  def remove(root, target, opts \\ []) do
    git = opts[:git] || "git"

    with {:ok, dir, branch} <- locate(root, target, opts[:branch], git) do
      if not File.dir?(dir) and not branch?(root, branch, git) do
        {:already_removed, dir, branch}
      else
        with :ok <- merged(root, branch, git),
             :ok <- clean(dir, git),
             :ok <- remove_tree(root, dir, git),
             :ok <- run(root, ["branch", "-D", branch], "deleting #{branch}", git) do
          {:ok, dir}
        end
      end
    end
  end

  defp locate(root, target, branch, git) do
    if path?(target) do
      dir = Path.expand(target)
      {:ok, dir, branch || checked_out(dir, git) || "lane/" <> Path.basename(dir)}
    else
      {:ok, LaneNew.default_dir(root, target), branch || "lane/" <> target}
    end
  end

  defp path?(target), do: Path.type(target) == :absolute or String.contains?(target, "/")

  defp checked_out(dir, git) do
    if File.dir?(dir) do
      case git(dir, ["symbolic-ref", "--short", "-q", "HEAD"], git) do
        {out, 0} -> String.trim(out)
        _ -> nil
      end
    end
  end

  defp branch?(root, branch, git),
    do:
      match?({_, 0}, git(root, ["show-ref", "--verify", "--quiet", "refs/heads/" <> branch], git))

  # A branch only the local base holds is not landed (`coding-loop/FR-257`).
  defp mirror(ref), do: if(ref =~ "/", do: ref, else: "origin/" <> ref)

  defp merged(root, branch, git) do
    base = root |> Gatehouse.Base.ref() |> mirror()

    case git(root, ["merge-base", "--is-ancestor", "refs/heads/" <> branch, base], git) do
      {_, 0} ->
        :ok

      {_, 1} ->
        {commits, 0} = git(root, ["log", "--oneline", "#{base}..refs/heads/#{branch}"], git)

        {:error,
         "#{branch} has commits #{base} lacks; nothing removed:\n#{String.trim(commits)}\n" <>
           "fix: land them first, then run this again"}

      {out, _} ->
        {:error, "cannot compare #{branch} with #{base}; nothing removed:\n" <> String.trim(out)}
    end
  end

  defp clean(dir, git) do
    if File.dir?(dir) do
      case git(dir, ["status", "--porcelain", "--untracked-files=all"], git) do
        {"", 0} ->
          :ok

        {out, 0} ->
          paths = out |> String.split("\n", trim: true) |> Enum.map_join("\n", &("  " <> &1))

          {:error,
           "#{dir} holds uncommitted work; nothing removed:\n#{paths}\n" <>
             "fix: commit it and land it, or remove it yourself, then run this again"}

        {out, _} ->
          {:error, "cannot read the status of #{dir}; nothing removed:\n" <> String.trim(out)}
      end
    else
      :ok
    end
  end

  defp remove_tree(root, dir, git) do
    if File.dir?(dir),
      do: run(root, ["worktree", "remove", dir], "removing #{dir}", git),
      else: :ok
  end

  defp run(root, args, step, git) do
    case git(root, args, git) do
      {_, 0} -> :ok
      {out, _} -> {:error, "#{step} failed:\n" <> String.trim(out)}
    end
  end

  defp already(dir, branch),
    do: "lane already removed: no worktree at #{dir} and no branch #{branch}"

  defp git(root, args, git), do: System.cmd(git, ["-C", root | args], stderr_to_stdout: true)
end
