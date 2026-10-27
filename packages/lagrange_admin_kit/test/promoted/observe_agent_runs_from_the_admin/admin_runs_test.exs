# Promoted from the archived change's contract grader.

defmodule Lagrange.Promoted.ObserveAgentRunsFromTheAdmin.ObserveRuns.AdminRunsTest do
  @moduledoc """
  `admin-console/FR-011` -- a browser error links to the run it came from.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Lagrange.Platform.TestSupport.Generators

  @moduletag given: [:operator]
  @moduletag signed_in: :operator

  defp report_error!(scope, overrides) do
    %{
      stack: "at render (https://frame.example.test/app.js:10:5)",
      page_url: "https://frame.example.test/",
      user_agent: "grader",
      count: 1,
      dropped: 0
    }
    |> Map.merge(Map.new(overrides))
    |> Lagrange.Engine.report_client_error!(scope: scope)
  end

  describe "admin-console/FR-011/S1" do
    @tag subject: "LagrangeAdminWeb.ClientErrorLive/a-browser-error-recorded-from-a-preview"
    test "a browser error recorded from a preview links to its variant's run page",
         %{conn: conn} do
      {_tenant, scope} = Generators.Tenancy.tenant_with_scope()
      run = Lagrange.Engine.Test.Generators.Engine.run(scope: scope)

      report_error!(scope,
        source: :preview,
        message: "Uncaught Error: slider",
        run_id: run.id,
        variant_id: Ecto.UUID.generate()
      )

      {:ok, view, _html} = live(conn, "/client-errors")

      assert has_element?(view, "table tbody tr", "Uncaught Error: slider")

      {:ok, run_view, _html} =
        view
        |> element("a[href='/runs/#{run.id}']")
        |> render_click()
        |> follow_redirect(conn)

      html = render_async(run_view)
      assert html =~ ~s(id="stages")
    end
  end
end
