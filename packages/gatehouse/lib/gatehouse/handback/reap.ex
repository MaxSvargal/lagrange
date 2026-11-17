defmodule Gatehouse.Handback.Reap do
  @moduledoc """
  Removes the temporary worktrees a gate left in the temporary directory
  (`testing/FR-1232`): a hand-back trial `gatehouse-handback-<pid>-<n>`
  whose process no longer exists, and a shadow `gatehouse-shadow-<key>`
  whose checkout is gone or that was not used for 2 days, registered or not.
  A trial whose process exists is never touched. Removal is
  `Gatehouse.WorktreeRemoval`, the removal `gc` uses (`coding-loop/FR-352`):
  a tree that still holds a file nobody can remove is kept and reported.
  Each checkout's worktree list is pruned after.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Executable, WorktreeRemoval}

  @shadow_days 2

  @doc """
  Reaps from `tmp` (default the temporary directory) for the checkout
  `root`; returns `[{:reaped, path} | {:kept, path, [{file, owner}]}]`.
  """
  @spec run(Path.t(), keyword()) :: [tuple()]
  def run(root, opts \\ []) do
    tmp = opts[:tmp] || System.tmp_dir!()
    cfg = Keyword.merge(opts, Application.get_env(:gatehouse, :worktree_removal, []))
    now = System.os_time(:second)

    names =
      case File.ls(tmp) do
        {:ok, names} -> Enum.sort(names)
        {:error, _} -> []
      end

    found =
      for name <- names, path = Path.join(tmp, name), File.dir?(path) do
        cond do
          trial = trial_pid(name) -> if alive?(trial), do: nil, else: {path, root}
          shadow?(name) -> stale_shadow(path, root, now)
          true -> nil
        end
      end

    results =
      for {path, owner_root} <- Enum.reject(found, &is_nil/1) do
        case WorktreeRemoval.remove(owner_root, path, cfg) do
          :ok -> {:reaped, path, owner_root}
          {:error, files} -> {:kept, path, files}
        end
      end

    roots = Enum.uniq([root | for({:reaped, _, r} <- results, do: r)])
    for r <- roots, do: git(r, ["worktree", "prune"])

    Enum.map(results, fn
      {:reaped, path, _} -> {:reaped, path}
      other -> other
    end)
  end

  defp trial_pid(name) do
    case Regex.run(~r/^gatehouse-handback-(\d+)-\d+$/, name) do
      [_, pid] -> pid
      _ -> nil
    end
  end

  defp shadow?(name), do: Regex.match?(~r/^gatehouse-shadow-\d+$/, name)

  # `ps -p` answers for a process of any account; `kill -0` does not.
  defp alive?(pid) do
    match?({_, 0}, System.cmd(Executable.command("ps"), ["-p", pid], stderr_to_stdout: true))
  end

  # `{path, the checkout that registers it}` when the shadow's checkout is
  # gone or nothing used it for 2 days; nil otherwise.
  defp stale_shadow(path, root, now) do
    case File.read(Path.join(path, ".git")) do
      {:ok, "gitdir: " <> gitdir} ->
        gitdir = String.trim(gitdir)

        cond do
          not File.dir?(gitdir) -> {path, root}
          old?([path, Path.join(gitdir, "HEAD")], now) -> {path, checkout_of(gitdir)}
          true -> nil
        end

      _ ->
        if old?([path], now), do: {path, root}
    end
  end

  # `<checkout>/.git/worktrees/<name>` names its checkout.
  defp checkout_of(gitdir), do: gitdir |> Path.dirname() |> Path.dirname() |> Path.dirname()

  defp old?(paths, now) do
    newest =
      for p <- paths,
          {:ok, %{mtime: m}} <- [File.stat(p, time: :posix)],
          reduce: 0,
          do: (acc -> max(acc, m))

    newest < now - @shadow_days * 86_400
  end

  defp git(root, args),
    do: System.cmd(Executable.command("git"), ["-C", root | args], stderr_to_stdout: true)
end
