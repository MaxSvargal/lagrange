# Promoted from openspec/changes/admin-screens-state-the-override-and-survive-bad-input/contract/a_run_page_reads_its_consumption_by_index_test.exs.
# A scenario test stops running the day its change is archived.

defmodule Lagrange.Promoted.AdminScreensStateTheOverrideAndSurviveBadInput.ARunPageReadsItsConsumptionByIndexTest do
  @moduledoc """
  `admin-console/FR-055/S1` -- the reads of the consumption table that a
  run's page makes are, planned with sequential scans off, answered by an
  index; and the page shows the run's tokens per model.

  The statements are those the page sends: taken off the repo's telemetry
  while the page mounts, then planned with `EXPLAIN` over the same
  parameters. Sequential scans are switched off so that the planner's choice
  on a test-sized table does not hide the missing index.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import LagrangeTestKit.Queries, only: [trace_queries: 2]

  import Phoenix.LiveViewTest

  alias Lagrange.Platform.TestSupport.Generators

  @moduletag given: [:operator]
  @moduletag signed_in: :operator

  defp record!(tenant, run, model, tokens) do
    Lagrange.Metering.record_consumption!(
      %{
        source: "run-page-index",
        source_event_id: "evt-#{System.unique_integer([:positive])}",
        key_origin: :platform_synthesized,
        tenant_ref: tenant.id,
        run_ref: run.id,
        model_ref: model,
        unit: :input_tokens,
        quantity: Decimal.new(tokens),
        backend_kind: :direct_api,
        funding_source: :platform_supplied,
        measurement: :platform_observed,
        occurred_at: DateTime.utc_now()
      },
      actor: Generators.Accounts.platform_admin()
    )
  end

  defp consumption_reads(fun) do
    {result, queries} = trace_queries(fun, from: :any)

    reads =
      for %{sql: sql, params: params} <- queries,
          String.starts_with?(sql, "SELECT") and String.contains?(sql, "consumption_records"),
          do: {sql, params}

    {result, reads}
  end

  defp plan({sql, params}) do
    Lagrange.Platform.TestRepo.query!("SET LOCAL enable_seqscan = off")

    ("EXPLAIN " <> sql)
    |> Lagrange.Platform.TestRepo.query!(params)
    |> Map.fetch!(:rows)
    |> Enum.map_join("\n", &hd/1)
  end

  describe "admin-console/FR-055/S1" do
    @describetag scenario: "admin-console/FR-055/S1"

    @tag given: [:tenant, :operator, scope: :platform_admin]
    test "every read of the consumption table is answered by an index", %{
      conn: conn,
      scope: scope,
      tenant: tenant
    } do
      run = Lagrange.Engine.Test.Generators.Engine.run(scope: scope)

      record!(tenant, run, "model-a", 1234)
      record!(tenant, run, "model-b", 77)

      {view, reads} =
        consumption_reads(fn ->
          {:ok, view, _html} = live(conn, "/runs/#{run.id}")
          render_async(view)
          view
        end)

      assert has_element?(view, "#consumption [data-model='model-a']", "1234")
      assert has_element?(view, "#consumption [data-model='model-b']", "77")

      assert [_ | _] = reads, "the page read no consumption rows"

      for read <- reads do
        plan = plan(read)

        refute plan =~ "Seq Scan on consumption_records",
               "a read of the run's rows scanned the table:\n#{elem(read, 0)}\n\n#{plan}"
      end
    end
  end
end
