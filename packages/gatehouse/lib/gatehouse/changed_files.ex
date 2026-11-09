defmodule Gatehouse.ChangedFiles do
  @moduledoc """
  The files a piece of work changed, relative to the repository root: every
  path `git diff --name-only <base>` lists, plus every untracked file git does
  not ignore, since `git diff` alone misses new files. Deleted files are
  listed too; a caller that reads files filters them out.
  """
  @moduledoc tier: :public

  @doc "Changed and untracked paths since `base` in the repository holding `dir`, sorted and unique."
  @spec list(String.t(), Path.t()) :: {:ok, [String.t()]} | {:error, String.t()}
  def list(base \\ "HEAD", dir \\ File.cwd!()) do
    with {:ok, root} <- git(["rev-parse", "--show-toplevel"], dir),
         root = String.trim(root),
         {:ok, diff} <- git(["diff", "--name-only", base], root),
         {:ok, new} <- git(["ls-files", "--others", "--exclude-standard"], root) do
      {:ok, (diff <> "\n" <> new) |> String.split("\n", trim: true) |> Enum.uniq() |> Enum.sort()}
    end
  end

  @doc "The repository root."
  @spec root() :: String.t()
  def root do
    {:ok, root} = git(["rev-parse", "--show-toplevel"], File.cwd!())
    String.trim(root)
  end

  defp git(args, dir) do
    case System.cmd("git", args, cd: dir, stderr_to_stdout: true) do
      {out, 0} -> {:ok, out}
      {out, _} -> {:error, "git failed: " <> String.trim(out)}
    end
  end
end
