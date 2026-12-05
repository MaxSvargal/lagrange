defmodule Lagrange.Loop.WorktreeSweep do
  @moduledoc """
  The loop host's worktree sweep (`deployment/FR-1622`): drops the `_build`
  and `deps` of each git worktree under the given roots (found up to three directories down, at
  REPO/KIND/TREE, and never searched inside) that has
  been quiet for `quiet_hours` (3 by default), with no process of this
  account inside it and no live run holding it. It never touches a
  worktree's source or a branch. Base clones (`*-base`) and the train queue
  (`trainq`, `trainq-*`) are kept.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Store.{Loop, TaskRun}

  @caches ["_build", "deps"]
  @depth 3
  @keep [~r/-base$/, ~r/^trainq(-.*)?$/]

  @type result :: %{swept: [Path.t()], kept: [{Path.t(), String.t()}]}

  @doc """
  One sweep over `roots`. Options: `:quiet_hours`, `:dry_run` (decide and
  drop nothing), `:held` (worktrees a live run holds), `:busy` (the working
  directories of this account's processes, default read from `/proc`) and
  `:now` (epoch seconds).
  """
  @spec run([Path.t()], keyword()) :: result()
  def run(roots, opts \\ []) do
    now = opts[:now] || System.os_time(:second)
    quiet = (opts[:quiet_hours] || 3) * 3600
    busy = Keyword.get_lazy(opts, :busy, &busy/0)
    held = MapSet.new(opts[:held] || [], &Path.expand/1)

    for root <- roots,
        root = Path.expand(root),
        dir <- trees(root, 1),
        sweepable?(Path.basename(dir), dir),
        reduce: %{swept: [], kept: []} do
      acc ->
        case why_kept(Path.dirname(dir), dir, {now, quiet}, busy, held) do
          nil ->
            if opts[:dry_run] != true, do: drop(dir)
            %{acc | swept: acc.swept ++ [dir]}

          why ->
            %{acc | kept: acc.kept ++ [{dir, why}]}
        end
    end
  end

  @doc "The worktrees of loops with a run still running or waiting on an answer."
  @spec held() :: [Path.t()]
  def held do
    ids =
      TaskRun
      |> Ash.Query.filter(state in [:running, :waiting])
      |> Ash.read!()
      |> Enum.map(& &1.loop_id)
      |> Enum.uniq()

    Loop
    |> Ash.Query.filter(id in ^ids)
    |> Ash.read!()
    |> Enum.flat_map(&List.wrap(&1.worktree))
  end

  # The git worktrees below `dir`, down to @depth levels; a worktree is never entered.
  defp trees(dir, level) do
    case File.ls(dir) do
      {:ok, names} ->
        for name <- Enum.sort(names),
            child = Path.join(dir, name),
            File.dir?(child),
            tree <- descend(child, level),
            do: tree

      _ ->
        []
    end
  end

  defp descend(child, level) do
    cond do
      File.exists?(Path.join(child, ".git")) -> [child]
      kept_name?(Path.basename(child)) -> []
      level < @depth and not symlink?(child) -> trees(child, level + 1)
      true -> []
    end
  end

  defp symlink?(path), do: match?({:ok, %{type: :symlink}}, File.lstat(path))

  defp kept_name?(name), do: Enum.any?(@keep, &Regex.match?(&1, name))

  # A git worktree or clone with a cache to drop, not one the sweep keeps by name.
  defp sweepable?(name, dir) do
    not kept_name?(name) and File.exists?(Path.join(dir, ".git")) and
      Enum.any?(@caches, &exists?(Path.join(dir, &1)))
  end

  defp why_kept(root, dir, {now, quiet}, busy, held) do
    hours = div(quiet, 3600)

    cond do
      MapSet.member?(held, dir) ->
        "a live run holds it"

      Enum.any?(busy, &(&1 == dir or String.starts_with?(&1, dir <> "/"))) ->
        "a process of this account is inside it"

      newest(dir) > now - quiet ->
        "touched within #{hours} h"

      (log = lane_log(root, dir)) && mtime(log) > now - quiet ->
        "its lane log #{log} moved within #{hours} h"

      true ->
        nil
    end
  end

  # The latest change to the worktree: the directory, its entries but the
  # caches, and its git index and HEAD.
  defp newest(dir) do
    entries =
      case File.ls(dir) do
        {:ok, names} -> for n <- names, n not in @caches, do: Path.join(dir, n)
        _ -> []
      end

    [dir | entries ++ git_files(dir)]
    |> Enum.map(&mtime/1)
    |> Enum.max(fn -> 0 end)
  end

  defp git_files(dir) do
    git = Path.join(dir, ".git")

    gitdir =
      case File.read(git) do
        {:ok, "gitdir: " <> path} -> Path.expand(String.trim(path), dir)
        _ -> git
      end

    [Path.join(gitdir, "index"), Path.join(gitdir, "HEAD")]
  end

  defp lane_log(root, dir) do
    name =
      dir
      |> Path.basename()
      |> String.replace_suffix("-wt", "")
      |> String.replace_suffix("-work", "")

    log = Path.join(root, name <> ".log")
    if File.exists?(log), do: log
  end

  defp mtime(path) do
    case File.lstat(path, time: :posix) do
      {:ok, %{mtime: mtime}} -> mtime
      _ -> 0
    end
  end

  defp exists?(path), do: match?({:ok, _}, File.lstat(path))

  # A cache that is a link is removed as a link, never followed.
  defp drop(dir) do
    for cache <- @caches, path = Path.join(dir, cache) do
      case File.lstat(path) do
        {:ok, %{type: :symlink}} -> File.rm(path)
        {:ok, %{type: :directory}} -> File.rm_rf(path)
        _ -> :ok
      end
    end
  end

  # The working directories of this account's processes; another account's
  # cannot be read and is not listed.
  defp busy do
    case File.ls("/proc") do
      {:ok, names} ->
        for name <- names,
            Regex.match?(~r/^\d+$/, name),
            {:ok, cwd} <- [File.read_link("/proc/#{name}/cwd")],
            do: cwd

      _ ->
        []
    end
  end
end
