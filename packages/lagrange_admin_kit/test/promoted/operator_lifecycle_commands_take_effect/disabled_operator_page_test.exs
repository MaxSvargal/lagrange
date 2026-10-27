# Promoted from openspec/changes/operator-lifecycle-commands-take-effect/contract/disabled_operator_page_test.exs.
# A scenario test stops running the day its change is archived.

defmodule Lagrange.Promoted.OperatorLifecycleCommandsTakeEffect.DisabledOperatorPageTest do
  @moduledoc """
  `operators/FR-017/S1` -- the next event of an open page, after the operator
  is disabled, leaves for sign-in.
  `operators/FR-017/S2` -- an open page nobody touches leaves on its own.

  The disable is made the way the release makes it from another node: the
  row and the stored tokens change, and nothing is broadcast, because
  `Axonn.PubSub` does not cross nodes. A page that only waited for that
  message would never hear of it.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  @moduletag given: [:operator]
  @moduletag signed_in: :operator
  setup do
    with_config(LagrangeAdminWeb.endpoint().otp_app(), [{LagrangeAdminWeb.OperatorAuth, tick_ms: 50}])

    :ok
  end

  defp disable_from_another_node(operator) do
    id = Ecto.UUID.dump!(operator.id)

    Ecto.Adapters.SQL.query!(
      Lagrange.Platform.TestRepo,
      "UPDATE operators SET disabled_at = now() WHERE id = $1",
      [id]
    )

    %Ash.BulkResult{status: :success} =
      Ash.bulk_update(
        Lagrange.Operators.Token,
        :revoke_all_stored_for_subject,
        %{subject: AshAuthentication.user_to_subject(operator)},
        strategy: [:atomic, :atomic_batches, :stream],
        authorize?: false,
        context: %{private: %{ash_authentication?: true}},
        return_errors?: true
      )

    :ok
  end

  describe "operators/FR-017/S1" do
    @describetag scenario: "operators/FR-017/S1"

    @tag subject: "operators/FR-017/S1/an-event-after-the-disable-leaves-for"
    @tag given: [:tenant, :operator]
    test "an event after the disable leaves for sign-in and changes nothing",
         %{tenant: tenant} = ctx do
      with_config(LagrangeAdminWeb.endpoint().otp_app(), [{LagrangeAdminWeb.OperatorAuth, tick_ms: 60_000}])
      {:ok, view, _html} = live(ctx.conn, "/tenants/#{tenant.id}")

      assert is_binary(render_hook(view, "dialog-cancel", %{})),
             "the page works before the disable"

      :ok = disable_from_another_node(ctx.operator)

      assert {:error, {:redirect, %{to: "/sign-in"}}} = render_hook(view, "dialog-cancel", %{})
    end

    @tag subject: "operators/FR-017/S1/a-new-request-is-refused-as-before"
    test "a new request is refused as before", ctx do
      :ok = disable_from_another_node(ctx.operator)
      assert ctx.conn |> get("/") |> redirected_to() == "/sign-in"
    end
  end

  describe "operators/FR-017/S2" do
    @describetag scenario: "operators/FR-017/S2"

    @tag subject: "operators/FR-017/S2/an-open-page-nobody-touches-leaves-on"
    @tag given: [:tenant, :operator]
    test "an open page nobody touches leaves on its own", %{tenant: tenant} = ctx do
      {:ok, view, _html} = live(ctx.conn, "/tenants/#{tenant.id}")

      :ok = disable_from_another_node(ctx.operator)

      assert_redirect(view, "/sign-in", 2_000)
    end

    @tag subject: "operators/FR-017/S2/an-enabled-operator-s-page-stays"
    @tag given: [:tenant, :operator]
    test "an enabled operator's page stays", %{tenant: tenant} = ctx do
      {:ok, view, _html} = live(ctx.conn, "/tenants/#{tenant.id}")

      send(view.pid, :check_operator_standing)
      _ = render(view)

      assert is_binary(render_hook(view, "dialog-cancel", %{}))
      assert render(view) =~ tenant.name
    end
  end
end
