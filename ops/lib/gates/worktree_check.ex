defmodule Ops.Gates.WorktreeCheck do
  @moduledoc """
  The first step of a prepush (`gates/FR-026`): `Gatehouse.OpenSpec.Warm.check/1` on the checkout, refusing
  a missing dependency artifact by name before any step compiles. It reads links and `priv/` directories and
  starts no `mix`; one that spends over its budget fails itself, so a slow check cannot hide in the cheap stage.

  The budget counts the CPU time the check spends, user and system, not the wall clock: on a host loaded
  many times over its cores each file call waits for a core, and a wall budget fails a check that did no
  more work (SCR-001 of `run-the-worktree-check-first-and-warm-new-lanes`). The check runs in a child
  `elixir` with only the check's code on its path, so the read-only steps that run beside this one in the
  gate's VM are not counted; the wall time is in the red message and not judged.
  """

  alias Gatehouse.OpenSpec.Warm

  @budget_ms 1_000

  @doc """
  Runs the check on `root`; raises `Mix.Error` with the findings, or when its CPU time is over `budget_ms:`.
  `check:` replaces the child run with a function of `root` measured in this VM, for a test.
  """
  @spec run(Path.t(), keyword()) :: :ok
  def run(root, opts \\ []) do
    budget = Keyword.get(opts, :budget_ms, @budget_ms)

    {cpu, wall, findings} =
      case Keyword.fetch(opts, :check) do
        {:ok, check} -> measure(fn -> check.(root) end)
        :error -> in_child(root)
      end

    cond do
      findings != [] ->
        Mix.raise("worktree_check:\n" <> Enum.join(Warm.describe(findings), "\n"))

      cpu > budget ->
        Mix.raise(
          "worktree_check: the check spent #{cpu} ms of CPU, over its budget of #{budget} ms (#{wall} ms wall)"
        )

      true ->
        :ok
    end
  end

  @doc "`{cpu_ms, wall_ms, result}` of `fun`: the VM's user and system time, and the wall clock, around it."
  @spec measure((-> result)) :: {non_neg_integer(), non_neg_integer(), result} when result: term()
  def measure(fun) do
    {cpu0, _} = :erlang.statistics(:runtime)
    wall0 = System.monotonic_time(:millisecond)
    result = fun.()
    {cpu1, _} = :erlang.statistics(:runtime)
    {cpu1 - cpu0, System.monotonic_time(:millisecond) - wall0, result}
  end

  @child """
  [dir] = System.argv()
  {cpu0, _} = :erlang.statistics(:runtime)
  wall0 = System.monotonic_time(:millisecond)
  findings = Gatehouse.OpenSpec.Warm.check(dir)
  {cpu1, _} = :erlang.statistics(:runtime)
  wall = System.monotonic_time(:millisecond) - wall0
  IO.write(Base.encode64(:erlang.term_to_binary({cpu1 - cpu0, wall, findings})))
  """

  defp in_child(root) do
    elixir = System.find_executable("elixir") || Mix.raise("worktree_check: no `elixir` on PATH")
    ebin = Warm |> :code.which() |> to_string() |> Path.dirname()

    case System.cmd(elixir, ["-pa", ebin, "-e", @child, root], stderr_to_stdout: true) do
      {out, 0} ->
        out |> String.trim() |> String.split("\n") |> List.last() |> Base.decode64!() |> decode()

      {out, status} ->
        Mix.raise("worktree_check: the check's child exited #{status}:\n" <> out)
    end
  end

  # `:safe` takes only atoms that exist here; loading `Warm` makes its findings' atoms exist.
  defp decode(binary) do
    Code.ensure_loaded!(Warm)
    :erlang.binary_to_term(binary, [:safe])
  end
end
