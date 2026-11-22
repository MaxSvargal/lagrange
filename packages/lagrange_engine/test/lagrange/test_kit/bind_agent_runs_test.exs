defmodule Lagrange.Engine.Test.BindAgentRunsTest do
  @moduledoc "`engine/FR-613`: a test binds the run port's adapter for itself and its processes."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Port.AgentRuns

  defp default,
    do:
      :lagrange_engine
      |> Application.get_env(AgentRuns, [])
      |> Keyword.get(:adapter, Lagrange.Engine.Port.Live)

  @tag scenario: "engine/FR-613/S1"
  @tag subject: "engine/FR-613/S1/bound-test-reads-its-adapter"
  test "a test that binds the fake reads it from a task" do
    :ok = Lagrange.Engine.Test.bind(AgentRuns, Lagrange.Engine.Port.Fake)

    assert Task.await(Task.async(&AgentRuns.impl/0)) == Lagrange.Engine.Port.Fake
  end

  @tag scenario: "engine/FR-613/S1"
  @tag subject: "engine/FR-613/S1/unbound-test-reads-default"
  test "a test that binds nothing reads the configured default from a task" do
    assert Task.await(Task.async(&AgentRuns.impl/0)) == default()
  end
end
