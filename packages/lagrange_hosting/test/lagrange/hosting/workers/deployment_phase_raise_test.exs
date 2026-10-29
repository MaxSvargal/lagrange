defmodule Lagrange.Hosting.Workers.DeploymentPhaseRaiseTest do
  @moduledoc """
  A phase that raises fails as that phase (`sandbox/FR-104/S3`), so the
  deployment rolls back rather than staying in the state it raised in.

  OBSERVED 2026-09-21 on production: `MigrationClassifier` raised
  `UndefinedFunctionError` in migrate, Oban discarded the job after its one
  attempt, and the row stayed in `migrating` with no failure recorded.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Workers.DeploymentWorker

  @tag subject: "Lagrange.Hosting.Workers.DeploymentWorker/exit-phase-s-failure-too"
  test "an exit is the phase's failure too" do
    work = fn _run -> exit(:noproc) end

    assert {:error, {:apply, output}} = DeploymentWorker.run_phase(work, %{}, :apply)
    assert output =~ "(exit) no process"
  end

  @tag subject:
         "Lagrange.Hosting.Workers.DeploymentWorker/phase-s-own-answer-passes-through-unchanged"
  test "a phase's own answer passes through unchanged" do
    assert {:ok, %{a: 1}} = DeploymentWorker.run_phase(&{:ok, &1}, %{a: 1}, :build)

    assert {:error, {:smoke, "no answer"}} =
             DeploymentWorker.run_phase(fn _ -> {:error, {:smoke, "no answer"}} end, %{}, :smoke)
  end
end
