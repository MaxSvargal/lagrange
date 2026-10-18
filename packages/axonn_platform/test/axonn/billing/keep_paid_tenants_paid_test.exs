defmodule Axonn.Billing.KeepPaidTenantsPaidTest do
  @moduledoc """
  The data migration that ships with derived plans: a tenant paid before
  billing existed stays paid once its plan is derived, with no subscription behind it.

  Driven through `Ecto.Migrator`, as
  `Axonn.Accounts.ConfirmAccountsAdmittedBeforeTheGateTest` is, so the
  migration's own `down` and `up` are graded inside the sandbox.

  `async: false`: the provider setting is global.
  """
  # Sync: binds the node-global billing provider config.
  use Axonn.Platform.DataCase, async: false
  import Axonn.Platform.TestSupport.Helpers, only: [reload: 1]

  # guards: billing/FR-003

  alias Axonn.Platform.TestRepo, as: Repo
  alias Axonn.Platform.TestSupport.Generators

  @version 20_260_930_070_730
  @migration Axonn.Repo.Migrations.KeepPaidTenantsPaid

  unless Code.ensure_loaded?(@migration) do
    Code.require_file(
      "../../../../../apps/axonn/priv/repo/migrations/20260930070730_keep_paid_tenants_paid.exs",
      __DIR__
    )
  end

  unless Code.ensure_loaded?(Axonn.Repo.Migrations.MovePaidPlansToPro) do
    Code.require_file(
      "../../../../../apps/axonn/priv/repo/migrations/20261007083400_move_paid_plans_to_pro.exs",
      __DIR__
    )
  end

  setup do
    previous = Application.get_env(:axonn, Axonn.Billing)
    Application.put_env(:axonn, Axonn.Billing, provider: Axonn.Billing.Providers.Fake)
    Axonn.Billing.Providers.Fake.reset()

    on_exit(fn ->
      if previous,
        do: Application.put_env(:axonn, Axonn.Billing, previous),
        else: Application.delete_env(:axonn, Axonn.Billing)
    end)
  end

  @tag subject: "Axonn.Billing/tenant-paid-before-billing-still"
  test "a tenant paid before billing is still paid after its plan is derived" do
    paid = Generators.Tenancy.active_tenant()
    free = Generators.Tenancy.active_tenant()
    set_plan!(paid, "paid")

    migrate(:down)
    migrate(:up)

    for statement <- Axonn.Repo.Migrations.MovePaidPlansToPro.statements(),
        do: Repo.query!(statement)

    assert {:ok, paid} = Axonn.Tenancy.derive_tenant_plan(reload(paid), authorize?: false)
    assert paid.plan == :pro
    assert paid.plan_override == :pro
    assert paid.plan_override_reason == "paid before billing"

    assert {:ok, free} = Axonn.Tenancy.derive_tenant_plan(reload(free), authorize?: false)
    assert free.plan == :free
    assert free.plan_override == nil
  end

  @tag subject: "Axonn.Billing/without-migration-same-tenant-derived"
  test "without the migration the same tenant is derived free" do
    paid = Generators.Tenancy.active_tenant()
    set_plan!(paid, "paid")
    migrate(:down)

    for statement <- Axonn.Repo.Migrations.MovePaidPlansToPro.statements(),
        do: Repo.query!(statement)

    assert {:ok, paid} = Axonn.Tenancy.derive_tenant_plan(reload(paid), authorize?: false)
    assert paid.plan == :free
  end

  defp migrate(direction) do
    assert [@version] ==
             Ecto.Migrator.run(Repo, [{@version, @migration}], direction,
               all: true,
               log: false,
               migration_lock: false
             )
  end

  defp set_plan!(tenant, plan) do
    Repo.query!("UPDATE tenants SET plan = $1 WHERE id = $2", [plan, Ecto.UUID.dump!(tenant.id)])
  end
end
