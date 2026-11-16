defmodule Lagrange.Loop.Steward.Repository do
  @moduledoc """
  The repository's name (`coding-loop/FR-516`, design D1): the base name of
  its main working tree, the parent of the git common directory, so every
  checkout and every lane worktree of one repository gives one name. Outside
  git it is the base name of the directory.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Git

  @doc "The name of the repository `root` is a checkout of."
  @spec name(Path.t()) :: String.t()
  def name(root) do
    with true <- File.dir?(root),
         {:ok, common} <-
           Git.run(root, ["rev-parse", "--path-format=absolute", "--git-common-dir"]),
         "" <> main <- main_tree(common) do
      Path.basename(main)
    else
      _ -> Path.basename(root)
    end
  end

  # A bare repository has no working tree: its own directory names it.
  defp main_tree(common) do
    if Path.basename(common) == ".git", do: Path.dirname(common), else: common
  end
end
