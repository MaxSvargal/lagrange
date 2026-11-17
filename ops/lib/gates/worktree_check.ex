defmodule Ops.Gates.WorktreeCheck do
  @moduledoc """
  The first step of a prepush (`gates/FR-026`): `Gatehouse.OpenSpec.Warm.check/1` on the checkout, refusing
  a missing dependency artifact by name before any step compiles. It reads links and `priv/` directories and
  starts no `mix`; one that takes over its budget fails itself, so a slow check cannot hide in the cheap stage.
  """

  alias Gatehouse.OpenSpec.Warm

  @budget_ms 1_000

  @doc "Runs the check on `root`; raises `Mix.Error` with the findings, or when over `budget_ms:`."
  @spec run(Path.t(), keyword()) :: :ok
  def run(root, opts \\ []) do
    check = Keyword.get(opts, :check, &Warm.check/1)
    budget = Keyword.get(opts, :budget_ms, @budget_ms)
    {micros, findings} = :timer.tc(fn -> check.(root) end)
    ms = div(micros, 1000)

    cond do
      findings != [] ->
        Mix.raise("worktree_check:\n" <> Enum.join(Warm.describe(findings), "\n"))

      ms > budget ->
        Mix.raise("worktree_check: the check took #{ms} ms, over its budget of #{budget} ms")

      true ->
        :ok
    end
  end
end
