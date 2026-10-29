defmodule Lagrange.Hosting.Test.GivenNamesTest do
  @moduledoc "`testing/FR-310`: the hosting package's `given:` names."
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.TestKit.Context

  setup do
    with_config(:lagrange_hosting, sandbox_mechanisms: %{stub: __MODULE__})
    :ok
  end

  @tag scenario: "testing/FR-310/S2"
  test "the hosting project wins over the engine's" do
    %{tenant: tenant, project: project} = Context.build(%{given: [:project]})

    assert %Lagrange.Hosting.Project{} = project
    assert project.owner_ref == tenant.id
  end

  for {state, expected} <- [{nil, :admitted}, building: :building, live: :live, failed: :failed] do
    @tag scenario: "testing/FR-310/S1"
    test "a deployment named #{inspect(state)} is #{expected}" do
      %{project: project, environment: environment, deployment: deployment} =
        Context.build(%{given: [deployment: unquote(state)]})

      assert environment.project_id == project.id
      assert environment.target_stack == :stub
      assert {deployment.environment_ref, deployment.state} == {environment.id, unquote(expected)}
    end
  end
end
