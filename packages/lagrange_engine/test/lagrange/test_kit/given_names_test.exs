defmodule Lagrange.Engine.Test.GivenNamesTest do
  @moduledoc "`testing/FR-024`, `testing/FR-310`: the engine's `given:` names."
  use Lagrange.Engine.Test.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.TestKit.Context

  @tag given: [:project]
  @tag scenario: "testing/FR-024/S1"
  test "a project brings its tenant and scope", %{tenant: tenant, scope: scope, project: project} do
    assert Lagrange.Scope.tenant_id(scope) == tenant.id
    assert project.owner_ref == tenant.id
  end

  @tag given: [:run]
  @tag scenario: "testing/FR-310/S1"
  test "a run brings its thread, project, scope and tenant", context do
    %{tenant: tenant, project: project, thread: thread, run: run} = context

    assert thread.project_id == project.id
    assert {run.thread_id, run.project_id, run.tenant_id} == {thread.id, project.id, tenant.id}
    assert run.current_stage == run.starting_stage
  end

  @doc false
  def product_project(%{scope: scope}, _option), do: {:product_project, scope}

  @tag scenario: "testing/FR-310/S3"
  test "a product's name wins over the package's" do
    with_config(:lagrange_kernel, [
      {Context, names: [project: {[:scope], {__MODULE__, :product_project}}]}
    ])

    %{scope: scope, project: project} = Context.build(%{given: [:project]})
    assert project == {:product_project, scope}
  end
end
