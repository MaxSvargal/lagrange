# Promoted from openspec/changes/admin-screens-state-the-override-and-survive-bad-input/contract/a_malformed_list_event_leaves_the_list_connected_test.exs.
# A scenario test stops running the day its change is archived.

defmodule Lagrange.Promoted.AdminScreensStateTheOverrideAndSurviveBadInput.AMalformedListEventLeavesTheListConnectedTest do
  @moduledoc """
  `admin-console/FR-054/S1` -- a page size that is not a number leaves the
  list connected and as it was, and the log names the event and the operator
  and not the value.
  `admin-console/FR-054/S2` -- a preset the list does not hold, a field it
  does not have, an index that is not a number and filters that are not a map
  each leave it so.
  `admin-console/FR-054/S3` -- a page size the list offers still navigates.

  The events are sent as the browser's hook would, with
  `Phoenix.LiveViewTest.render_hook/3`; a crash of the LiveView is the
  test process exiting.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest

  @moduletag given: [:tenant, :operator]
  @moduletag signed_in: :operator

  defp assert_unchanged(view, tenant) do
    assert Process.alive?(view.pid)
    assert render(view) =~ tenant.name
  end

  describe "admin-console/FR-054/S1" do
    @describetag scenario: "admin-console/FR-054/S1"

    for path <- ["/tenants", "/users"] do
      @tag subject: "admin-console/FR-054/S1/a-page-size-that-is-not-a"
      test "a page size that is not a number is refused on #{path}", ctx do
        {:ok, view, _html} = live(ctx.conn, unquote(path))

        log =
          capture_log(fn ->
            render_hook(view, "select-page-size", %{"select_per_page" => %{"value" => "oops"}})
          end)

        assert Process.alive?(view.pid)
        assert log =~ "select-page-size"
        assert log =~ ctx.operator.id
        refute log =~ "oops"
      end
    end

    @tag subject: "admin-console/FR-054/S1/the-rows-the-page-showed-are-still"
    test "the rows the page showed are still shown", ctx do
      {:ok, view, _html} = live(ctx.conn, "/tenants")
      assert render(view) =~ ctx.tenant.name

      capture_log(fn ->
        render_hook(view, "select-page-size", %{"select_per_page" => %{"value" => "oops"}})
      end)

      assert_unchanged(view, ctx.tenant)
    end
  end

  describe "admin-console/FR-054/S2" do
    @describetag scenario: "admin-console/FR-054/S2"

    @tag subject: "admin-console/FR-054/S2/a-preset-the-list-does-not-hold"
    test "a preset the list does not hold, a field it lacks, a bad index", ctx do
      {:ok, view, _html} = live(ctx.conn, "/tenants")

      capture_log(fn ->
        # The list has the field, and no presets for it.
        render_hook(view, "filter-preset-selected", %{"field" => "state", "preset-index" => "0"})
        assert_unchanged(view, ctx.tenant)

        render_hook(view, "filter-preset-selected", %{"field" => "nope", "preset-index" => "0"})
        assert_unchanged(view, ctx.tenant)

        render_hook(view, "filter-preset-selected", %{"field" => "state", "preset-index" => "x"})
        assert_unchanged(view, ctx.tenant)
      end)
    end

    @tag subject: "admin-console/FR-054/S2/filters-that-are-not-a-map-a"
    test "filters that are not a map, a search that is not a string", ctx do
      {:ok, view, _html} = live(ctx.conn, "/tenants")

      capture_log(fn ->
        render_hook(view, "change-filter", %{"filters" => "oops"})
        assert_unchanged(view, ctx.tenant)

        render_hook(view, "index-search", %{"index_search" => %{"value" => 7}})
        assert_unchanged(view, ctx.tenant)

        render_hook(view, "select-page-size", %{})
        assert_unchanged(view, ctx.tenant)
      end)
    end
  end

  describe "admin-console/FR-054/S3" do
    @describetag scenario: "admin-console/FR-054/S3"

    test "a page size the list offers navigates", ctx do
      {:ok, view, _html} = live(ctx.conn, "/tenants")

      render_hook(view, "select-page-size", %{"select_per_page" => %{"value" => "50"}})

      assert assert_patch(view) =~ "per_page=50"
      assert_unchanged(view, ctx.tenant)
    end
  end
end
