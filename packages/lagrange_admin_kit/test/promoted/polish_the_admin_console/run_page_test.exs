defmodule Lagrange.Promoted.PolishTheAdminConsole.RunPageTest do
  @moduledoc """
  `{#admin-console/FR-010/S2}`, `{#admin-console/FR-010/S3}` -- a run's page
  lists the browser errors reported for it, each linking to its entry, and
  reads its events a page at a time: the earliest first, in sequence, and
  "Show more" continues from the last one shown with none repeated or
  skipped.

  The errors are reported the way a preview reports them
  (`Lagrange.Engine.report_client_error!/2`). The events are seeded with their
  `seq` set, as `EmitRunEvent` would number them: emitting 205 through the
  run's lifecycle is not what this grades.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  import LagrangeAdminWeb.OperatorFixtures

  @moduletag given: [:tenant, scope: :platform_admin]
  setup %{conn: conn, scope: scope} do
    run = Lagrange.Engine.Test.Generators.run(scope: scope)
    operator = enrolled_operator()
    %{conn: sign_in(conn, operator), operator: operator, scope: scope, run: run}
  end

  defp shown(view) do
    ~r/id="event-(\d+)"/
    |> Regex.scan(render(view), capture: :all_but_first)
    |> Enum.map(fn [seq] -> String.to_integer(seq) end)
  end

  @tag scenario: "admin-console/FR-010/S2"
  test "a run lists its browser errors, linking to each", ctx do
    error =
      Lagrange.Engine.report_client_error!(
        %{
          source: :render,
          message: "Uncaught TypeError: cart is undefined",
          page_url: "/",
          run_id: ctx.run.id,
          count: 1,
          dropped: 0
        },
        scope: ctx.scope
      )

    other = Lagrange.Engine.Test.Generators.run(scope: ctx.scope)

    Lagrange.Engine.report_client_error!(
      %{
        source: :render,
        message: "Another run broke",
        page_url: "/elsewhere",
        run_id: other.id,
        count: 1,
        dropped: 0
      },
      scope: ctx.scope
    )

    {:ok, view, _html} = live(ctx.conn, "/runs/#{ctx.run.id}")
    render_async(view)

    assert has_element?(view, "#client-errors", "cart is undefined")
    refute has_element?(view, "#client-errors", "Another run broke")

    assert has_element?(
             view,
             "#client-error-#{error.id} a[href='/client-errors/#{error.id}/show']"
           )
  end

  @tag scenario: "admin-console/FR-010/S3"
  test "a run with exactly 200 events shows all of them and no more button", ctx do
    admitted = length(Lagrange.Engine.list_events_for_run!(ctx.run.id, scope: ctx.scope))

    Ash.Seed.seed!(
      Lagrange.Engine.RunEvent,
      for(
        seq <- (admitted + 1)..200//1,
        do: %{
          run_id: ctx.run.id,
          tenant_id: ctx.run.tenant_id,
          seq: seq,
          kind: :plan,
          payload: %{"n" => seq}
        }
      )
    )

    {:ok, view, _html} = live(ctx.conn, "/runs/#{ctx.run.id}")
    render_async(view)
    assert shown(view) == Enum.to_list(1..200)
    refute has_element?(view, "#more-events")
  end

  @tag scenario: "admin-console/FR-010/S3"
  test "a long run's events come a page at a time", ctx do
    # Two full pages and one more: a page that re-read the last event shown
    # would come up one short, and the rest one page later. The run's
    # admission already recorded the first events.
    admitted = length(Lagrange.Engine.list_events_for_run!(ctx.run.id, scope: ctx.scope))

    Ash.Seed.seed!(
      Lagrange.Engine.RunEvent,
      for(
        seq <- (admitted + 1)..401//1,
        do: %{
          run_id: ctx.run.id,
          tenant_id: ctx.run.tenant_id,
          seq: seq,
          kind: :plan,
          payload: %{"n" => seq}
        }
      )
    )

    {:ok, view, _html} = live(ctx.conn, "/runs/#{ctx.run.id}")
    render_async(view)
    assert shown(view) == Enum.to_list(1..200)

    view |> element("#more-events") |> render_click()
    assert shown(view) == Enum.to_list(1..400)

    view |> element("#more-events") |> render_click()
    assert shown(view) == Enum.to_list(1..401)
    refute has_element?(view, "#more-events")
  end
end
