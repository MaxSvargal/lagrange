defmodule Lagrange.Engine.Meter.LiveConformanceTest do
  @moduledoc """
  `Lagrange.Platform.Ports.Meter` against the meter conformance suite
  (`verification/FR-037`); it needs only Postgres, so it runs on every push.
  """
  use Lagrange.Platform.DataCase, async: true

  use Lagrange.Ports.Conformance,
    port: :meter,
    adapter: Lagrange.Platform.Ports.Meter,
    tier: :every_push

  use Lagrange.Engine.Meter.Conformance, adapter: Lagrange.Platform.Ports.Meter
end
