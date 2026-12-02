defmodule Lagrange.Loop.PoolFiles do
  @moduledoc """
  Keeps a pool user's files removable by the loop's user
  (`coding-loop/FR-514`); the repair at the end of a turn is the turn
  script of `Lagrange.Loop.Agent.Cli`. `remove/3` removes
  a worktree, repeating what its own account cannot remove as the owner of
  each path (`Gatehouse.WorktreeRemoval`), and keeps what neither can
  remove as an open item `status` names with its owner.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{HostProfile, Inbox}
  alias Lagrange.Loop.Store.Item

  @key "pool-files:"

  @doc """
  Removes the worktree `path` of `root`; `:ok`, or `{:error, files}` with
  each `{file, owner}` left, recorded as an open item `status` reads.
  Options: `:profile` (its accounts' users may remove their own files) and
  those of `Gatehouse.WorktreeRemoval.remove/3`.
  """
  @spec remove(Path.t(), Path.t(), keyword()) :: :ok | {:error, [{Path.t(), String.t()}]}
  def remove(root, path, opts \\ []) do
    cfg =
      opts
      |> Keyword.put_new(:accounts, users(opts[:profile]))
      |> Keyword.merge(Application.get_env(:lagrange_loop, :gc_removal, []))

    case Gatehouse.WorktreeRemoval.remove(root, path, cfg) do
      :ok ->
        Inbox.close(root, @key <> path)
        :ok

      {:error, files} ->
        Inbox.open(root, %{
          kind: "notice",
          addressee: "orchestrator",
          reason:
            "worktree #{path} kept: " <>
              Enum.map_join(files, ", ", fn {file, owner} -> "#{file} (owner #{owner})" end),
          key: @key <> path,
          data: %{"files" => Enum.map(files, fn {file, owner} -> [file, owner] end)}
        })

        {:error, files}
    end
  end

  @doc "The `status` lines of the worktrees a removal kept (`coding-loop/FR-514/S3`)."
  @spec lines(Path.t()) :: String.t()
  def lines(root) do
    Item
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(like(key, "pool-files:%"))
    |> Ash.read!()
    |> case do
      [] -> ""
      items -> Enum.map_join(items, "", &"Not removable: #{&1.reason}\n") <> "\n"
    end
  end

  defp users(%HostProfile{accounts: accounts}),
    do: for(a <- accounts || [], user = Map.get(a, :user), uniq: true, do: user)

  defp users(_profile), do: []
end
