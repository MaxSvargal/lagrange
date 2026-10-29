defmodule Lagrange.Hosting.Promoted.PublishWithoutTakingTheLiveVersionDown.PhaseRaiseTest do
  @moduledoc """
  Promoted out of the archived change publish-without-taking-the-live-version-down.

  A phase that raises fails as that phase (`sandbox/FR-115/S1`).

  OBSERVED 2026-09-21 on production: `MigrationClassifier` raised in migrate,
  Oban discarded the job, and the deployment sat in `migrating` with nothing
  recorded. Landed in `bd403e23` ahead of this change; this graded copy keeps
  it under the requirement that now names it.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Workers.DeploymentWorker

  @tag subject: "Lagrange.Hosting.Workers.DeploymentWorker/raise-is-phase-failure-with"
  test "a raise is the phase's failure, with the exception as its output" do
    work = fn _run -> raise ArgumentError, "boom" end

    assert {:error, {:migrate, output}} = DeploymentWorker.run_phase(work, %{}, :migrate)
    assert output =~ "ArgumentError"
    assert output =~ "boom"
  end

  @tag subject: "Lagrange.Hosting.Workers.DeploymentWorker/exit-is-phase-failure-too"
  test "an exit is the phase's failure too" do
    assert {:error, {:apply, output}} =
             DeploymentWorker.run_phase(fn _ -> exit(:noproc) end, %{}, :apply)

    assert output =~ "(exit) no process"
  end
end
