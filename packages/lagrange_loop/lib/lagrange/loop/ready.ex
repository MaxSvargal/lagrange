defmodule Lagrange.Loop.Ready do
  @moduledoc """
  A worktree's readiness before its gate run takes a seat
  (`coding-loop/FR-691`): the disk above the floor of the run's kind
  (`Gatehouse.Disk`), then the lock and build check every worktree shares
  (`Gatehouse.OpenSpec.WorktreeReady`, `coding-loop/FR-833`). Any gap refuses the
  run, its cause named.
  """
  @moduledoc tier: :internal

  @doc """
  `:ok`, or `{:refused, kind, line}` with `kind` `:disk` or `:not_ready`.
  Options: `:kind` (the disk floor's run kind, default `:precommit`),
  `:cmd` (`fn argv, dir, env -> {output, status} end`, default
  `Lagrange.Loop.Prepared.run_mix/3`) and `:free` (the free bytes, for a test).
  """
  @spec check(Path.t(), keyword()) :: :ok | {:refused, :disk | :not_ready, String.t()}
  def check(dir, opts \\ []) do
    with :ok <- disk(dir, opts),
         do:
           Gatehouse.OpenSpec.WorktreeReady.check(dir,
             cmd: opts[:cmd] || (&Lagrange.Loop.Prepared.run_mix/3)
           )
  end

  defp disk(dir, opts) do
    case Gatehouse.Disk.status(
           opts[:kind] || :precommit,
           Keyword.put(Keyword.take(opts, [:free]), :root, dir)
         ) do
      {:environment, :disk, line} -> {:refused, :disk, line}
      _ok_or_unreadable -> :ok
    end
  end
end
