defmodule Lagrange.Billing.KeepPaidTenantsPaidTest do
  @moduledoc """
  The data migration that ships with derived plans: a tenant paid before
  billing existed stays paid once its plan is derived, with no subscription behind it.

  Driven through `Ecto.Migrator`, as
  `Lagrange.Accounts.ConfirmAccountsAdmittedBeforeTheGateTest` is, so the
  migration's own `down` and `up` are graded inside the sandbox.
  """
  use Lagrange.Platform.DataCase, async: true
  import Lagrange.Platform.TestSupport.Helpers, only: [reload: 1]

  # guards: billing/FR-003

  alias Lagrange.Platform.TestRepo, as: Repo
  alias Lagrange.Platform.TestSupport.Generators

  @version 20_260_930_070_730
  @migration Lagrange.Repo.Migrations.KeepPaidTenantsPaid

  unless Code.ensure_loaded?(@migration) do
    Code.require_file(
      "../../../../lagrange_kernel/priv/repo/migrations/20260930070730_keep_paid_tenants_paid.exs",
      __DIR__
    )
  end

  unless Code.ensure_loaded?(Lagrange.Repo.Migrations.MovePaidPlansToPro) do
    Code.require_file(
      "../../../priv/repo/migrations/20261007083400_move_paid_plans_to_pro.exs",
      __DIR__
    )
  end

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_billing, [
      {Lagrange.Billing.Payments, provider: PaymentProviders.Providers.Fake}
    ])
  end

  @tag subject: "Lagrange.Billing/tenant-paid-before-billing-still"
  test "a tenant paid before billing is still paid after its plan is derived" do
    paid = Generators.Tenancy.active_tenant()
    free = Generators.Tenancy.active_tenant()
    set_plan!(paid, "paid")

    migrate(:down)
    migrate(:up)

    for statement <- Lagrange.Repo.Migrations.MovePaidPlansToPro.statements(),
        do: Repo.query!(statement)

    assert {:ok, paid} = Lagrange.Tenancy.derive_tenant_plan(reload(paid), authorize?: false)
    assert paid.plan == :pro
    assert paid.plan_override == :pro
    assert paid.plan_override_reason == "paid before billing"

    assert {:ok, free} = Lagrange.Tenancy.derive_tenant_plan(reload(free), authorize?: false)
    assert free.plan == :free
    assert free.plan_override == nil
  end

  @tag subject: "Lagrange.Billing/without-migration-same-tenant-derived"
  test "without the migration the same tenant is derived free" do
    paid = Generators.Tenancy.active_tenant()
    set_plan!(paid, "paid")
    migrate(:down)

    for statement <- Lagrange.Repo.Migrations.MovePaidPlansToPro.statements(),
        do: Repo.query!(statement)

    assert {:ok, paid} = Lagrange.Tenancy.derive_tenant_plan(reload(paid), authorize?: false)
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
