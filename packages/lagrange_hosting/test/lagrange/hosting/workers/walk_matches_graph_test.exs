defmodule Lagrange.Hosting.Workers.WalkMatchesGraphTest do
  @moduledoc """
  The worker's phase walk stays inside the resource's declared graph
  (`sandbox/FR-238`). The walk is the worker's and the graph is the
  resource's; this is what keeps them from drifting in the direction that
  matters, a walk the resource would refuse.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Deployment
  alias Lagrange.Hosting.Workers.DeploymentWorker

  @tag subject: "Lagrange.Hosting.Deployment/admitted-each-consecutive-pair-walk-last-live"
  test "admitted, each consecutive pair of the walk, and the last to live are allowed moves" do
    walk = [:admitted | DeploymentWorker.phase_states()] ++ [:live]

    refused =
      walk
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.reject(fn [from, to] -> allowed?(from, to) end)

    assert refused == [],
           "the worker walks moves the resource does not declare: #{inspect(refused)}"
  end

  @tag subject: "Lagrange.Hosting.Deployment/every-working-phase-walk-may-roll-back"
  test "every working phase of the walk may roll back and may fail" do
    for state <- DeploymentWorker.phase_states() do
      assert allowed?(state, :rolling_back), "#{state} cannot roll back"
      assert allowed?(state, :failed), "#{state} cannot fail"
    end
  end

  defp allowed?(from, to) do
    Deployment
    |> AshStateMachine.Info.state_machine_transitions(:advance)
    |> Enum.any?(&(from in List.wrap(&1.from) and to in List.wrap(&1.to)))
  end
end
