defmodule Axonn.Operators.HouseWorkOnlyTest do
  @moduledoc """
  `Validations.HouseWorkOnly` on `Run.:admit` (`operators/FR-005/S3`). The operator here gives a reason, so the refusal is the validation's
  and not the audit's (`operators/FR-004/S3`), and the bypass authorizes the
  write, so it is not a policy's either.
  """
  # Sync: every operator shares the one house tenant.
  use Axonn.Platform.DataCase, async: false

  alias Axonn.TestSupport.Generators

  setup do
    email = "operator-#{System.unique_integer([:positive])}@example.test"
    {:ok, operator} = Axonn.Operators.create_operator(email, authorize?: false)
    %{operator: operator}
  end

  defp thread_in(tenant_id) do
    ash = [authorize?: false, context: %{tenant_id: tenant_id}]

    project =
      Axonn.Hosting.create_project!(tenant_id, "p-#{System.unique_integer([:positive])}", ash)

    thread = Axonn.Engine.open_thread!(tenant_id, project.id, %{title: "t"}, ash)
    {project, thread}
  end

  defp admit(tenant_id, operator) do
    {project, thread} = thread_in(tenant_id)

    Axonn.Engine.admit_run(
      %{
        tenant_id: tenant_id,
        thread_id: thread.id,
        project_id: project.id,
        starting_stage: :planner,
        instruction: "work",
        scope_snapshot: %{"tenant_id" => tenant_id}
      },
      actor: operator,
      tenant: tenant_id,
      context: %{tenant_id: tenant_id, operator_reason: "house work only test"}
    )
  end

  test "a run under a customer tenant is refused, with a reason given", %{operator: operator} do
    customer = Generators.Tenancy.active_tenant()

    assert {:error, %Ash.Error.Invalid{} = error} = admit(customer.id, operator)
    assert Exception.message(error) =~ "house tenant"
  end

  test "a run under the operator's house tenant is admitted", %{operator: operator} do
    assert {:ok, run} = admit(operator.house_tenant_id, operator)
    assert run.tenant_id == operator.house_tenant_id
  end

  test "any other actor is not asked", %{operator: _operator} do
    customer = Generators.Tenancy.active_tenant()
    assert {:ok, _run} = admit(customer.id, Generators.Accounts.platform_admin())
  end
end
