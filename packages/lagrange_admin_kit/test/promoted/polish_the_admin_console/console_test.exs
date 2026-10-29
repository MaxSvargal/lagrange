defmodule Lagrange.Promoted.PolishTheAdminConsole.ConsoleTest do
  @moduledoc """
  `{#admin-console/FR-015/S2}` -- a row offers only the item actions its
  state allows, and a crafted click on one it does not offer changes nothing.
  `{#admin-console/FR-016/S1}` -- the thread list, a thread's page and a
  run's page each show the thread's tenant as a link to the tenant's page,
  and the link opens it.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Lagrange.Platform.TestSupport.Generators

  defp action(view, key, item),
    do: has_element?(view, "#item-action-#{key}-#{item.id}")

  defp subscribe!(tenant, plan) do
    now = DateTime.utc_now()

    Ash.Seed.seed!(Lagrange.Billing.Subscription, %{
      tenant_id: tenant.id,
      plan_id: plan.id,
      provider: "contract",
      status: :active,
      currency: "USD",
      current_period_start: DateTime.add(now, -1, :day),
      current_period_end: DateTime.add(now, 29, :day)
    })

    derive!(tenant)
  end

  defp derive!(tenant) do
    Lagrange.Tenancy.Tenant
    |> Ash.get!(tenant.id, authorize?: false)
    |> Lagrange.Tenancy.derive_tenant_plan!(authorize?: false)

    subscription!(tenant)
  end

  defp subscription!(tenant) do
    Lagrange.Billing.Subscription
    |> Ash.Query.set_tenant(tenant.id)
    |> Ash.read_one!(authorize?: false)
  end

  describe "row actions" do
    @describetag signed_in: :operator

    setup do
      with_config(:lagrange_billing, [
        {Lagrange.Billing.Payments, provider: LagrangePayments.Providers.Fake}
      ])
    end

    @tag scenario: "admin-console/FR-015/S2"
    test "a canceled subscription offers no plan change or cancellation", %{conn: conn} do
      plan =
        Lagrange.Billing.seed_plan!(
          %{key: "team", tier: :pro, prices: %{"USD" => 2500}, included_tokens: 1_000},
          authorize?: false
        )

      active = subscribe!(Generators.Tenancy.active_tenant(), plan)

      ended = Generators.Tenancy.active_tenant()
      subscribe!(ended, plan)
      Ash.Seed.update!(subscription!(ended), %{status: :canceled})
      canceled = derive!(ended)
      assert canceled.status == :canceled

      {:ok, view, _html} = live(conn, "/billing/subscriptions")

      for key <- ~w(change_plan cancel) do
        assert action(view, key, active)
        refute action(view, key, canceled)
      end

      assert action(view, "credit", canceled)

      render_hook(view, "item-action", %{"action-key" => "cancel", "item-id" => canceled.id})
      refute has_element?(view, "#step-up-prompt")
      refute has_element?(view, "#action-confirm-modal")
      assert subscription!(ended).cancel_at_period_end == false
    end
  end

  describe "tenant links" do
    @describetag given: [:tenant, :operator, scope: :platform_admin]
    @describetag signed_in: :operator

    @tag scenario: "admin-console/FR-016/S1"
    test "the thread list, the thread and its run link to the tenant", %{
      conn: conn,
      tenant: tenant,
      scope: scope
    } do
      run = Lagrange.Engine.Test.Generators.Engine.run(scope: scope)
      link = "a[data-link='tenant'][href='/tenants/#{tenant.id}']"

      for path <- ["/threads", "/threads/#{run.thread_id}", "/runs/#{run.id}"] do
        {:ok, view, _html} = live(conn, path)
        assert has_element?(view, link), "#{path} shows no link to the tenant"
      end

      {:ok, view, _html} = live(conn, "/runs/#{run.id}")
      render_async(view)

      {:ok, _tenant_view, html} =
        view |> element(link) |> render_click() |> follow_redirect(conn)

      assert html =~ tenant.name
    end
  end
end
