defmodule Lagrange.Promoted.ConfigureEachAgentInOnePlace.OperatorPermissionsTest do
  @moduledoc """
  Promoted out of the archived change configure-each-agent-in-one-place.

  The operator permissions panel, driven as an operator drives it
  (`operators/FR-012/S1`..`S3`), signed in through the admin's own form.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest
  import LagrangeAdminWeb.OperatorFixtures

  alias Lagrange.Operators.AuditEvent
  alias Lagrange.Operators.Operator

  @moduletag app: :lagrange_admin_kit

  setup %{conn: conn} do
    holder = Lagrange.Operators.grant_agent_configuration!(enrolled_operator(), authorize?: false)
    %{conn: conn, holder: holder, target: enrolled_operator(), reader: enrolled_operator()}
  end

  defp held?(operator),
    do: Ash.get!(Operator, operator.id, authorize?: false).configures_agents? == true

  defp grants_for(target) do
    AuditEvent
    |> Ash.read!(authorize?: false)
    |> Enum.filter(&(&1.action == "grant_agent_configuration" and &1.target_id == target.id))
  end

  defp open_grant(view, target) do
    view
    |> element("#operator-#{target.id} [data-flag='configures_agents?'] [data-action='grant']")
    |> render_click()

    view
    |> form("#permission-form", %{reason: "joins the agents rota"})
    |> render_submit()
  end

  describe "a holder grants a permission" do
    @tag subject: "LagrangeAdminWeb.OperatorLive.Permissions/the-grant-is-kept-and-the-audit"
    test "the grant is kept and the audit log names the actor and the reason", ctx do
      {:ok, view, _html} = live(sign_in(ctx.conn, ctx.holder), "/operators/permissions")

      open_grant(view, ctx.target)
      view |> form("#step-up-form", %{totp_code: code(ctx.holder.email, 1)}) |> render_submit()

      assert held?(ctx.target)

      assert has_element?(
               view,
               "#operator-#{ctx.target.id} [data-flag='configures_agents?']",
               "granted"
             )

      assert [event] = grants_for(ctx.target)
      assert event.operator_id == ctx.holder.id
      assert event.reason == "joins the agents rota"
      assert event.metadata["permission"] == "configures_agents?"
    end
  end

  describe "a non-holder reads the panel" do
    @tag subject: "LagrangeAdminWeb.OperatorLive.Permissions/no-control-is-offered-and-a-crafted"
    test "no control is offered and a crafted grant changes nothing", ctx do
      {:ok, view, _html} = live(sign_in(ctx.conn, ctx.reader), "/operators/permissions")

      assert has_element?(view, "#operator-#{ctx.holder.id} [data-flag='configures_agents?']")
      refute has_element?(view, "[data-action]")

      params = %{
        "operator_id" => ctx.reader.id,
        "flag" => "configures_agents?",
        "direction" => "grant",
        "reason" => "crafted"
      }

      render_hook(view, "item-action", params)
      render_hook(view, "open", Map.delete(params, "reason"))
      render_hook(view, "permission", params)

      if has_element?(view, "#step-up-form") do
        view
        |> form("#step-up-form", %{totp_code: code(ctx.reader.email, 1)})
        |> render_submit()
      end

      refute held?(ctx.reader)
      assert grants_for(ctx.reader) == []
    end
  end

  describe "a stale second factor" do
    @tag subject:
           "LagrangeAdminWeb.OperatorLive.Permissions/asks-for-a-code-before-anything-changes"
    test "asks for a code before anything changes", ctx do
      {:ok, view, _html} = live(sign_in(ctx.conn, ctx.holder), "/operators/permissions")

      open_grant(view, ctx.target)

      assert has_element?(view, "#step-up-prompt")
      refute held?(ctx.target)
      assert grants_for(ctx.target) == []

      view |> element("#step-up-prompt button", "Cancel") |> render_click()
      refute held?(ctx.target)
    end
  end
end
