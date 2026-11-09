defmodule Lagrange.Observability.CatalogStaticEventsTest do
  @moduledoc "The telemetry rule reads the catalog without a configured product (`testing/FR-1171/S1`)."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [without_config: 2]

  alias Lagrange.Observability.Catalog

  @tag scenario: "testing/FR-1171/S1"
  test "the platform's events are listed with no product configured" do
    :persistent_term.erase({Lagrange.Observability.Declarations, :all})
    without_config(:lagrange_kernel, [:product])

    events = Catalog.events()

    assert [:lagrange, :observability, :reporter] in events
    assert Lagrange.Verification.Runtime.event() in events
  end
end
