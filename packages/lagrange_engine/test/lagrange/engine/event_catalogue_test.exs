defmodule Lagrange.Engine.EventCatalogueTest do
  @moduledoc "Each declared outward event type reaches the configured sinks (`webhooks/FR-002`)."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.EventCatalogue

  defmodule Sink do
    @moduledoc false
    def publish(tenant_id, type, data) do
      send(self(), {:published, tenant_id, type, data})
      :ok
    end
  end

  @tag subject: "webhooks/FR-002/artifact-recorded-is-delivered"
  test "a recorded artifact is published as artifact.recorded with its run, stage and detail" do
    engine = Application.get_env(:lagrange_engine, Lagrange.Engine, [])

    LagrangeTestKit.Config.with_config(:lagrange_engine, %{
      Lagrange.Engine => Keyword.put(engine, :event_sinks, [Sink])
    })

    event = %{
      tenant_id: "tenant-1",
      run_id: "run-1",
      stage_id: "stage-1",
      kind: :artifact_recorded,
      occurred_at: ~U[2026-10-29 10:00:00Z],
      payload: %{artifact_id: "artifact-1", type: "Report"}
    }

    assert EventCatalogue.publish(event) == :ok

    assert_received {:published, "tenant-1", "artifact.recorded",
                     %{
                       "run_id" => "run-1",
                       "stage_id" => "stage-1",
                       "occurred_at" => ~U[2026-10-29 10:00:00Z],
                       "detail" => %{artifact_id: "artifact-1", type: "Report"}
                     }}

    assert "artifact.recorded" in EventCatalogue.event_types()
  end
end
