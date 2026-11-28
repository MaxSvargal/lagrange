defmodule LagrangeAdminWeb.ModelTierLiveTest do
  @moduledoc """
  `/agents/tiers` and `/agents/caps` (`model-access/FR-028`, `FR-029`): the
  catalog's check shown as a binding is chosen, binds and caps published
  as new versions, and rollbacks; read-only for an operator without
  `configures_agents?`.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest
  import LagrangeAdminWeb.OperatorFixtures

  alias Lagrange.ModelAccess

  setup %{conn: conn} do
    operator =
      Lagrange.Operators.grant_agent_configuration!(enrolled_operator(), authorize?: false)

    %{conn: conn, operator: operator}
  end

  @tag subject: "LagrangeAdminWeb.ModelTierLive/admin-console-fr-035-s1-every-tier"
  test "admin-console/FR-035/S1 every tier and the fallback", ctx do
    {:ok, view, _html} = live(sign_in(ctx.conn, ctx.operator), "/agents/tiers")

    for tier <- Lagrange.ModelAccess.Catalog.tiers() do
      refute has_element?(view, "#bindings [data-tier='#{tier}']", "unbound")
    end

    assert has_element?(view, "#bindings [data-tier='fast']", "claude-haiku-4-5-20251001")

    fallback = Lagrange.Engine.Profiles.Defaults.fallback_model() || "none"
    assert has_element?(view, "#fallback[data-fallback='#{fallback}']", "configuration")
  end

  @tag subject: "LagrangeAdminWeb.ModelTierLive/a-binding-shows-the-catalog-s-check"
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

  @tag subject: "LagrangeAdminWeb.ModelTierLive/a-plan-s-caps-publish-with-a"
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

  @tag subject: "LagrangeAdminWeb.ModelTierLive/a-refused-field-is-marked-under-it"
  test "a binding with no note and a cap with a negative budget are marked under their fields",
       ctx do
    conn = sign_in(ctx.conn, ctx.operator)
    {:ok, view, _html} = live(conn, "/agents/tiers")

    view |> element("#bind-new") |> render_click()
    view |> form("#bind-form", tier: %{note: ""}) |> render_submit()

    assert LagrangeAdminKit.FieldErrors.under(view, "tier[note]") != ""
    refute has_element?(view, "#bind-error")

    {:ok, caps, _html} = live(conn, "/agents/caps")
    caps |> element("[data-plan='free'] [data-action='edit']") |> render_click()

    caps
    |> form("#cap-form", cap: %{stage_budget_usd: "-1", note: "negative"})
    |> render_submit()

    assert LagrangeAdminKit.FieldErrors.under(caps, "cap[stage_budget_usd]") != ""
    refute has_element?(caps, "#cap-error")
  end

  @tag subject: "LagrangeAdminWeb.ModelTierLive/a-refusal-with-no-input-is-in-the-error-line"
  test "a cap whose version another publish took first is refused on its plan in the error line",
       ctx do
    {:ok, caps, _html} = live(sign_in(ctx.conn, ctx.operator), "/agents/caps")
    caps |> element("[data-plan='free'] [data-action='edit']") |> render_click()
    another_publish_takes_each_version_first()

    caps |> form("#cap-form", cap: %{note: "second"}) |> render_submit()

    assert has_element?(caps, "#cap-form #cap-error", "Plan has already been taken")
  end

  defp another_publish_takes_each_version_first do
    Lagrange.Platform.TestRepo.query!("""
    CREATE FUNCTION take_the_version_first() RETURNS trigger AS $$
    DECLARE twin model_plan_caps := NEW;
    BEGIN
      IF pg_trigger_depth() = 1 THEN
        twin.id := gen_random_uuid();
        INSERT INTO model_plan_caps SELECT (twin).*;
      END IF;
      RETURN NEW;
    END $$ LANGUAGE plpgsql
    """)

    Lagrange.Platform.TestRepo.query!("""
    CREATE TRIGGER take_the_version_first BEFORE INSERT ON model_plan_caps
    FOR EACH ROW EXECUTE FUNCTION take_the_version_first()
    """)
  end

  @tag subject: "LagrangeAdminWeb.ModelTierLive/an-operator-without-the-permission-reads-and"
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
