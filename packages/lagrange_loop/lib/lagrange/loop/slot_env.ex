defmodule Lagrange.Loop.SlotEnv do
  @moduledoc """
  The environment of a command the runner spawns in a slot or worktree
  (`coding-loop/FR-10330`): the loop runtime's `MIX_BUILD_ROOT`, `MIX_BUILD_PATH`,
  `MIX_DEPS_PATH`, `MIX_LOCKFILE` and `LAGRANGE_PATH` are unset unless the caller
  names one, so the slot uses its own `_build` and `deps`.
  """
  @moduledoc tier: :internal

  @extra ["LAGRANGE_PATH"]

  @doc "`env` with each runtime variable it does not name set to `nil` (unset)."
  @spec env([{String.t(), String.t() | nil}]) :: [{String.t(), String.t() | nil}]
  def env(env \\ []) do
    env ++
      for name <- Gatehouse.Worktrees.Add.unset() ++ @extra,
          not List.keymember?(env, name, 0),
          do: {name, nil}
  end

  @doc "`System.cmd/3` with `env/1` applied to its `:env` option, over the variables `Lagrange.Env` declares."
  @spec cmd(String.t(), [String.t()], keyword()) :: {Collectable.t(), non_neg_integer()}
  def cmd(exe, args, opts \\ []),
    do: System.cmd(exe, args, Keyword.put(opts, :env, child_env(Keyword.get(opts, :env, []))))

  defp child_env(env),
    do: Map.to_list(Map.merge(Map.new(Lagrange.Env.child()), Map.new(env(env))))
end
