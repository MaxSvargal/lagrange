defmodule Gatehouse.Tests.ChildEnv do
  @moduledoc """
  The `env:` of a child `mix` or `elixir` that a test starts with
  `System.cmd/3`.

  A gate lane runs its suite with `LAGRANGE_GATE`, `LAGRANGE_TEST_KIT_MOUNT`,
  `GATEHOUSE_TEST_PASSES` and `MIX_TEST_PARTITION` set for itself. A child
  inherits them, so a child suite would deselect its own resources, mount
  nothing or write its passes over the parent's. `env/1` clears the four and
  then adds the caller's pairs, which win, so a child is a whole run of its
  own whatever lane or gate its parent runs in.

  The source rule `child_run_env` refuses a test-side `System.cmd` of `mix`
  or `elixir` whose `env:` does not come from `env/1`.
  """
  @moduledoc tier: :public

  @cleared ~w(LAGRANGE_GATE LAGRANGE_TEST_KIT_MOUNT GATEHOUSE_TEST_PASSES MIX_TEST_PARTITION)

  @doc """
  The four gate variables cleared, then `extra`; a name in `extra` keeps
  the value `extra` gives it.
  """
  @spec env([{String.t(), String.t() | nil}]) :: [{String.t(), String.t() | nil}]
  def env(extra \\ []) do
    given = MapSet.new(extra, &elem(&1, 0))
    for(name <- @cleared, not MapSet.member?(given, name), do: {name, nil}) ++ extra
  end
end
