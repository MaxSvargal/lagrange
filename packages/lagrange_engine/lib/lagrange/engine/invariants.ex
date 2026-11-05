defmodule Lagrange.Engine.Invariants do
  @moduledoc """
  The registry of the rules work in flight must keep (`agents/FR-265`), and
  the one way they are run: after each transition the product reports, and
  by its sweep worker once a minute. The rules are the configured pipeline's
  (`agents/FR-392`).

  A broken rule is recorded through `Lagrange.Engine.Walls.record/1` as a wall
  of kind `:invariant`, with its code, the subject and the facts; a repeat
  counts on the same wall. A rule with a repair is repaired, and the wall
  records when. Each subject is repaired at most once per pass, so a repair
  whose own check still fails waits for the next pass instead of looping.

  ## Never fails the work

  Checking and recording rescue everything. After a transition the check
  runs in a task under the engine's task supervisor, after the commit, so a rule
  that raises cannot undo the transition it was checking (`S3`); the next
  sweep checks the phase again.
  """
  @moduledoc tier: :public

  require Logger

  alias Lagrange.Engine.Walls

  @doc """
  The rules, in the order a pass runs them: the configured pipeline's
  `lifecycle invariants`. A test may replace them with
  `config :lagrange_engine, #{inspect(__MODULE__)}, rules: [...]`.
  """
  @spec rules() :: [module()]
  def rules,
    do:
      :lagrange_engine
      |> Lagrange.Config.get_env(__MODULE__, [])
      |> Keyword.get_lazy(:rules, &Lagrange.Engine.Pipelines.invariants/0)

  @doc "Every rule's code, in registry order."
  @spec codes() :: [atom()]
  def codes, do: Enum.map(rules(), & &1.code())

  @doc "One pass over a tenant's live work: the sweep's. Always `:ok`."
  @spec sweep(Ecto.UUID.t()) :: :ok
  def sweep(tenant_id) when is_binary(tenant_id), do: pass({:tenant, tenant_id})

  @doc "One pass over one run. Always `:ok`."
  @spec check_run(Ecto.UUID.t()) :: :ok
  def check_run(run_id) when is_binary(run_id), do: pass({:run, run_id})

  @doc """
  Checks `run_id`'s rules in a task of its own, for a caller that has just
  committed a transition. Always `:ok`, whatever the task does.

  On when `config :lagrange_engine, #{inspect(__MODULE__)}, after_transition: true`.
  Off by default, so a test's own records are not repaired underneath it by a
  check it did not ask for. A test of the check turns it on.
  """
  @spec after_transition(Ecto.UUID.t()) :: :ok
  def after_transition(run_id) when is_binary(run_id) do
    if after_transition?(), do: start_check(run_id), else: :ok
  end

  defp after_transition? do
    :lagrange_engine
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(:after_transition, false)
  end

  defp start_check(run_id) do
    case Task.Supervisor.start_child(Lagrange.Engine.Config.task_supervisor(), fn ->
           check_run(run_id)
         end) do
      {:ok, _pid} -> :ok
      {:error, reason} -> warn("run #{run_id}", "no check started", reason)
    end
  end

  @doc """
  Checks `subject` against `rule`, repairing and recording it when broken.
  Always `:ok`.
  """
  @spec apply_rule(module(), Lagrange.Engine.Invariant.subject()) :: :ok
  def apply_rule(rule, %{run_id: run_id} = subject) do
    case rule.check(subject) do
      :ok -> :ok
      {:broken, facts} -> record(rule, run_id, facts, repair(rule, subject, facts))
    end
  rescue
    error -> warn(inspect(rule), "check of run #{run_id} raised", Exception.message(error))
  end

  defp pass(scope) do
    Enum.each(rules(), fn rule ->
      rule |> subjects(scope) |> Enum.each(&apply_rule(rule, &1))
    end)
  end

  defp subjects(rule, scope) do
    rule.subjects(scope)
  rescue
    error ->
      warn(inspect(rule), "subjects of #{inspect(scope)} raised", Exception.message(error))
      []
  end

  defp repair(rule, subject, facts) do
    case rule.repair(subject, facts) do
      :ok -> Lagrange.Engine.Clock.now()
      :none -> nil
      {:error, reason} -> repair_failed(rule, subject, reason)
    end
  rescue
    error ->
      warn(inspect(rule), "repair of run #{subject.run_id} raised", Exception.message(error))
      nil
  end

  defp repair_failed(rule, subject, reason) do
    warn(inspect(rule), "repair of run #{subject.run_id} failed", reason)
    nil
  end

  defp record(rule, run_id, facts, repaired_at) do
    Walls.record(%{
      run_id: run_id,
      code: rule.code(),
      kind: :invariant,
      detail: facts,
      repaired_at: repaired_at
    })
  end

  defp warn(who, what, why) do
    Logger.warning("agents: invariant #{who}: #{what}: #{inspect(why)}")
    :ok
  end
end
