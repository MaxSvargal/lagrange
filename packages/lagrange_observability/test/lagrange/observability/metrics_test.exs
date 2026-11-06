defmodule Lagrange.Observability.MetricsTest do
  @moduledoc "The platform's metric list names only events their emitters declare (`platform/FR-094`)."
  # Sync: telemetry_modules -- with_config replaces the registered modules for the whole node
  use ExUnit.Case, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Observability.Catalog
  alias Lagrange.Observability.Telemetry

  defmodule Emitter do
    @moduledoc false
    def events, do: [[:fixture, :emitted]]
    def metrics, do: [Elixir.Telemetry.Metrics.counter("fixture.emitted.count")]
  end

  defmodule Stray do
    @moduledoc false
    def events, do: [[:fixture, :emitted]]
    def metrics, do: [Elixir.Telemetry.Metrics.counter("fixture.stray.count")]
  end

  defmodule Silent do
    @moduledoc false
    def events, do: [[:fixture, :silent]]
  end

  defp undeclared do
    declared =
      Enum.flat_map(Catalog.entries(), &Catalog.events/1) ++
        Catalog.events() ++ Catalog.hand_written() ++ Telemetry.library_events()

    for %{event_name: event} <- Telemetry.metrics(), event not in declared, do: event
  end

  @tag scenario: "platform/FR-094/S3"
  test "each metric names an event in the emitting package's events/0" do
    with_config(:lagrange_observability,
      telemetry_modules: [Lagrange.Engine.Telemetry, Emitter, Silent]
    )

    assert undeclared() == []
    assert "fixture.emitted.count" in Enum.map(Telemetry.metrics(), &Enum.join(&1.name, "."))
  end

  @tag scenario: "platform/FR-094/S3"
  test "a metric whose event its package does not declare is caught" do
    with_config(:lagrange_observability, telemetry_modules: [Stray])

    assert undeclared() == [[:fixture, :stray]]
  end

  test "the repo's metrics read the repo's own prefix" do
    [query] = Catalog.external()
    names = for %{event_name: ^query, name: name} <- Telemetry.metrics(), do: List.last(name)

    assert names == [:total_time, :decode_time, :query_time, :queue_time, :idle_time]
  end
end
