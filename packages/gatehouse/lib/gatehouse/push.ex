defmodule Gatehouse.Push do
  @moduledoc """
  A push of HEAD to a remote branch that survives the branch moving
  meanwhile (`verification/FR-1166`). Each attempt is a plain `git push`, so
  the `pre-push` hook gates it; a tree that already passed skips the steps
  its recorded passes cover. When the push fails and the remote branch is no
  longer an ancestor of HEAD, HEAD is rebased onto it and pushed again, at
  most `attempts` times. A conflicting rebase is aborted, leaving the branch
  as it was, and the conflicting files are named.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Config

  @attempts 3

  @doc """
  Pushes HEAD of the checkout at `root` to `branch` on `remote`. `opts`:
  `:remote` (`"origin"`), `:branch` (`"main"`) and `:attempts` (#{@attempts}).
  """
  @spec run(Path.t(), keyword()) :: {:ok, pos_integer()} | {:error, String.t()}
  def run(root \\ Config.root(), opts \\ []) do
    remote = Keyword.get(opts, :remote, "origin")
    branch = Keyword.get(opts, :branch, "main")
    attempt(root, remote, branch, 1, Keyword.get(opts, :attempts, @attempts))
  end

  defp attempt(root, remote, branch, n, attempts) do
    case git(root, ["push", remote, "HEAD:refs/heads/" <> branch]) do
      {_, 0} ->
        {:ok, n}

      {out, _} ->
        with :moved <- moved(root, remote, branch, out),
             :ok <- retry_left(n, attempts, remote, branch),
             :ok <- rebase(root, remote, branch) do
          Mix.shell().info("push: #{remote}/#{branch} moved; rebased onto it, pushing again")
          attempt(root, remote, branch, n + 1, attempts)
        end
    end
  end

  defp moved(root, remote, branch, out) do
    with {_, 0} <- git(root, ["fetch", "-q", remote, branch]),
         {_, 1} <- git(root, ["merge-base", "--is-ancestor", "FETCH_HEAD", "HEAD"]) do
      :moved
    else
      _ -> {:error, "push: rejected, and not because #{remote}/#{branch} moved:\n" <> out}
    end
  end

  defp retry_left(n, attempts, _remote, _branch) when n < attempts, do: :ok

  defp retry_left(n, _attempts, remote, branch),
    do: {:error, "push: #{remote}/#{branch} moved on each of #{n} attempts; push again later"}

  defp rebase(root, remote, branch) do
    case git(root, ["rebase", "-q", "--rebase-merges", "FETCH_HEAD"]) do
      {_, 0} ->
        :ok

      {out, _} ->
        {files, _} = git(root, ["diff", "--name-only", "--diff-filter=U"])
        git(root, ["rebase", "--abort"])
        {:error, conflict(String.split(files, "\n", trim: true), remote, branch, out)}
    end
  end

  defp conflict([], remote, branch, out),
    do: "push: rebasing onto #{remote}/#{branch} failed; the branch is as it was:\n" <> out

  defp conflict(files, remote, branch, _out) do
    "push: rebasing onto #{remote}/#{branch} conflicts in #{Enum.join(files, ", ")}; " <>
      "the rebase was aborted and the branch is as it was"
  end

  defp git(root, args), do: System.cmd("git", args, cd: root, stderr_to_stdout: true)
end
