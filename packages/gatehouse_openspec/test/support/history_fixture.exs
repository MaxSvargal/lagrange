defmodule Gatehouse.OpenSpec.HistoryFixture do
  @moduledoc "Builds a fixture base history with git, each commit at a fixed time."

  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, git_init: 1]

  @doc "A git repository on `main` with one commit at `at`."
  def repo!(root, at) do
    git_init(root)
    put(root, "README.md", "fixture\n")
    commit!(root, "Start", at)
    root
  end

  @doc "Runs git in `root` with both commit dates at `at`; returns its trimmed output."
  def git!(root, args, at \\ nil) do
    env = if at, do: [{"GIT_AUTHOR_DATE", at}, {"GIT_COMMITTER_DATE", at}], else: []
    {out, 0} = System.cmd("git", args, cd: root, env: env, stderr_to_stdout: true)
    String.trim(out)
  end

  @doc "Commits every change in `root` at `at`; returns the sha."
  def commit!(root, message, at) do
    git!(root, ~w(add -A))
    git!(root, ["commit", "-q", "--allow-empty", "--no-verify", "-m", message], at)
    git!(root, ~w(rev-parse HEAD))
  end

  @doc """
  Lands lane `lane`: a branch from `main` whose one commit at `first`
  writes `files`, merged into `main` at `at`. Returns the merge's sha.
  """
  def land!(root, lane, first, at, files \\ %{}) do
    git!(root, ["checkout", "-q", "-B", lane, "main"])
    for {path, body} <- files, do: put(root, path, body)
    commit!(root, "Work on #{lane}", first)
    git!(root, ~w(checkout -q main))
    git!(root, ["merge", "-q", "--no-ff", "-m", "Merge #{lane}: work", lane], at)
    git!(root, ~w(rev-parse HEAD))
  end

  @doc "Reverts merge `sha` on `main` at `at`; returns the revert's sha."
  def revert!(root, sha, at) do
    git!(root, ["revert", "-m", "1", "--no-edit", sha], at)
    git!(root, ~w(rev-parse HEAD))
  end
end
