defmodule Lagrange.Loop.Steward.Repository do
  @moduledoc """
  The repository's name (`coding-loop/FR-516`, design D1): the base name of
  its main working tree, the parent of the git common directory, so every
  checkout and every lane worktree of one repository gives one name. Outside
  git it is the base name of the directory.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Git
  alias Lagrange.Loop.Store.Loop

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

  @doc """
  The root of the checkout at `path` of the repository `name`
  (`coding-loop/FR-620`), as git names it: `{:error, what was found}` for a path that is no
  directory, no checkout, or a checkout whose main working tree or `origin`
  is named for another repository. A clone carries the name of the directory
  it is in, so only its `origin` says what it is a clone of.
  """
  @spec checkout(Path.t(), String.t()) :: {:ok, Path.t()} | {:error, String.t()}
  def checkout(path, name) do
    cond do
      not File.dir?(path) ->
        {:error, "there is no checkout at #{path}"}

      Git.run(path, ["rev-parse", "--show-prefix"]) != {:ok, ""} ->
        {:error, "#{path} is not a git checkout"}

      other = Enum.find([name(path), origin(path)], &(&1 not in [nil, name])) ->
        {:error, "#{path} is a checkout of #{other}"}

      true ->
        {:ok, Git.run!(path, ["rev-parse", "--show-toplevel"])}
    end
  end

  @doc "The checkouts the loops of the repository `name` run in, the newest loop's first."
  @spec loop_checkouts(String.t()) :: [Path.t()]
  def loop_checkouts(name) do
    Loop
    |> Ash.Query.filter(fragment("? LIKE '%/' || ?", repo_root, ^name))
    |> Ash.Query.distinct(:repo_root)
    |> Ash.Query.distinct_sort(inserted_at: :desc)
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.select([:repo_root])
    |> Ash.read!()
    |> Enum.map(& &1.repo_root)
  end

  @doc "Whether the checkout at `root` has a remote `origin`."
  @spec origin?(Path.t()) :: boolean()
  def origin?(root), do: origin(root) != nil

  @doc "The ref a staging deploy of `root` takes as main: the mirror's, else its own (`coding-loop/FR-620`)."
  @spec main(Path.t()) :: String.t()
  def main(root), do: if(origin?(root), do: "origin/main", else: "main")

  # The base name of the checkout's `origin`, or nil.
  defp origin(path) do
    case Git.run(path, ["remote", "get-url", "origin"]) do
      {:ok, url} -> url |> Path.basename() |> Path.basename(".git")
      {:error, _} -> nil
    end
  end

  # A bare repository has no working tree: its own directory names it.
  defp main_tree(common) do
    if Path.basename(common) == ".git", do: Path.dirname(common), else: common
  end
end
