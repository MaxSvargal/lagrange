defmodule AxonnAdminWeb.ModelTierLiveTest do
  @moduledoc """
  `/agents/tiers` and `/agents/caps` (`model-access/FR-028`, `FR-029`): the
  catalog's check shown as a binding is chosen, binds and caps published
  as new versions, and rollbacks; read-only for an operator without
  `configures_agents?`.
  """
  # Sync: publishes the node-global plan caps.
  use AxonnAdminKit.ConnCase, async: false

  import Phoenix.LiveViewTest
  import AxonnAdminWeb.OperatorFixtures

  alias Axonn.ModelAccess

  setup %{conn: conn} do
    operator = Axonn.Operators.grant_agent_configuration!(enrolled_operator(), authorize?: false)
    %{conn: conn, operator: operator}
  end

  @tag subject: "AxonnAdminWeb.ModelTierLive/admin-console-fr-035-s1-every-tier"
  test "admin-console/FR-035/S1 every tier and the fallback", ctx do
    {:ok, view, _html} = live(sign_in(ctx.conn, ctx.operator), "/agents/tiers")

    for tier <- Axonn.ModelAccess.Catalog.tiers() do
      refute has_element?(view, "#bindings [data-tier='#{tier}']", "unbound")
    end

    assert has_element?(view, "#bindings [data-tier='fast']", "claude-haiku-4-5-20251001")

    fallback = Axonn.Engine.Profiles.Defaults.fallback_model() || "none"
    assert has_element?(view, "#fallback[data-fallback='#{fallback}']", "configuration")
  end

  @tag subject: "AxonnAdminWeb.ModelTierLive/a-binding-shows-the-catalog-s-check"
  test "a binding shows the catalog's check, then publishes and rolls back", ctx do
    {:ok, view, _html} = live(sign_in(ctx.conn, ctx.operator), "/agents/tiers")

    view |> element("#bind-new") |> render_click()

    view
    |> form("#bind-form",
      tier: %{name: "reasoning", model: "claude-opus-5-5", provider: "anthropic"}
    )
    |> render_change()

    assert has_element?(view, "#catalog-check", "accepts")

    view
    |> form("#bind-form", tier: %{model: "claude-opus-5-5", note: "the strongest"})
    |> render_submit()

    assert has_element?(view, "#bindings [data-tier='reasoning']", "published v1")

    view |> element("#bind-new") |> render_click()

    view
    |> form("#bind-form",
      tier: %{
        name: "reasoning",
        model: "claude-sonnet-5-5",
        provider: "anthropic",
        note: "cheaper"
      }
    )
    |> render_submit()

    [v2, v1] = ModelAccess.tier_history!(actor: ctx.operator)
    assert {v2.version, v2.model} == {2, "claude-sonnet-5-5"}

    view |> element("#tier-#{v1.id} [data-action='rollback']") |> render_click()
    view |> form("#confirm-form", note: "opus again") |> render_submit()

    assert %{version: 3, model: "claude-opus-5-5", rolled_back_from: 1} =
             hd(ModelAccess.tier_history!(actor: ctx.operator))
  end

  @tag subject: "AxonnAdminWeb.ModelTierLive/a-plan-s-caps-publish-with-a"
  test "a plan's caps publish with a budget per stage", ctx do
    {:ok, view, _html} = live(sign_in(ctx.conn, ctx.operator), "/agents/caps")

    view |> element("[data-plan='free'] [data-action='edit']") |> render_click()

    view
    |> form("#cap-form",
      cap: %{max_tier: "balanced", max_effort: "high", stage_budget_usd: "2.5", note: "free"}
    )
    |> render_submit()

    assert has_element?(view, "#caps [data-plan='free']", "$2.5")

    assert [%{plan: :free, max_effort: "high"}] =
             ModelAccess.current_plan_caps!(actor: ctx.operator)
  end

  @tag subject: "AxonnAdminWeb.ModelTierLive/an-operator-without-the-permission-reads-and"
  test "an operator without the permission reads, and cannot bind", ctx do
    conn = sign_in(ctx.conn, enrolled_operator())
    {:ok, view, _html} = live(conn, "/agents/tiers")

    assert has_element?(view, "#read-only")
    refute has_element?(view, "#bind-new")
    assert render_hook(view, "bind", %{}) =~ "Only an operator who configures agents"

    {:ok, caps, _html} = live(conn, "/agents/caps")
    refute has_element?(caps, "[data-action]")
  end
end
