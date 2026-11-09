defmodule Gatehouse.OpenSpec.LaneDone do
  @moduledoc """
  Removes a landed lane (`coding-loop/FR-257`): the worktree that
  `Gatehouse.OpenSpec.LaneNew` made for NAME and its branch, only when the
  branch is an ancestor of the local `origin/main`. An unmerged branch is
  refused with its commits named and nothing removed; a worktree with
  uncommitted files keeps `git worktree remove`'s refusal.
  """

  alias Gatehouse.OpenSpec.LaneNew

  @doc """
  Removes the lane `name` of checkout `root`; `:branch` names another
  branch than `lane/NAME`.
  """
  @spec remove(Path.t(), String.t(), keyword()) :: {:ok, Path.t()} | {:error, String.t()}
  def remove(root, name, opts \\ []) do
    branch = opts[:branch] || "lane/" <> name
    base = "origin/main"
    dir = LaneNew.default_dir(root, name)

    with :ok <- merged(root, branch, base),
         :ok <- remove_tree(root, dir),
         :ok <- run(root, ["branch", "-D", branch], "deleting #{branch}") do
      {:ok, dir}
    end
  end

  defp merged(root, branch, base) do
    case git(root, ["merge-base", "--is-ancestor", "refs/heads/" <> branch, base]) do
      {_, 0} ->
        :ok

      {_, 1} ->
        {commits, 0} = git(root, ["log", "--oneline", "#{base}..refs/heads/#{branch}"])

        {:error,
         "#{branch} has commits #{base} lacks; nothing removed:\n#{String.trim(commits)}\n" <>
           "fix: land them first, then run this again"}

      {out, _} ->
        {:error, "cannot compare #{branch} with #{base}; nothing removed:\n" <> String.trim(out)}
    end
  end

  defp remove_tree(root, dir) do
    if File.dir?(dir),
      do: run(root, ["worktree", "remove", dir], "removing #{dir}"),
      else: :ok
  end

  defp run(root, args, step) do
    case git(root, args) do
      {_, 0} -> :ok
      {out, _} -> {:error, "#{step} failed:\n" <> String.trim(out)}
    end
  end

  defp git(root, args), do: System.cmd("git", ["-C", root | args], stderr_to_stdout: true)
end
