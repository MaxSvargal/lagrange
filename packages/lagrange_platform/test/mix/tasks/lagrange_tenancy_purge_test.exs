defmodule Lagrange.Tenancy.PurgeTaskTest do
  @moduledoc """
  `mix lagrange.tenancy.purge` queues a purge for a gone organization and refuses
  a live one (`tenancy/FR-015`).
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Tenancy.Workers.PurgeTenant
  alias Lagrange.Platform.TestSupport.Generators
  alias Mix.Tasks.Lagrange.Tenancy.Purge, as: Task

  setup do
    LagrangeTestKit.Shell.capture()
  end

  @tag subject: "Mix.Tasks.Lagrange.Tenancy.Purge/queues-pass-1-id-no"
  test "queues pass 1 for an id with no tenant row" do
    gone = Ecto.UUID.generate()

    Task.run([gone])

    assert_received {:mix_shell, :info, ["queued purge job " <> _]}
    assert_enqueued(worker: PurgeTenant, args: %{"tenant_id" => gone, "pass" => 1})
  end

  @tag subject: "Mix.Tasks.Lagrange.Tenancy.Purge/refuses-tenant-still-has-row"
  test "refuses a tenant that still has a row" do
    live = Generators.Tenancy.active_tenant()

    assert catch_exit(Task.run([live.id])) == {:shutdown, 1}
    assert_received {:mix_shell, :error, ["not queued: :tenant_still_exists"]}
    assert :ok = Lagrange.Platform.Test.settle()
    assert {:ok, %{}} = Ash.get(Lagrange.Tenancy.Tenant, live.id, authorize?: false)
  end
end
