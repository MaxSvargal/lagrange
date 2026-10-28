defmodule Lagrange.Engine.Meter.FakeConformanceTest do
  @moduledoc "`Lagrange.Engine.Meter.Fake` against the meter conformance suite (`verification/FR-037`)."
  use Lagrange.Engine.Test.DataCase, async: true
  use Lagrange.Ports.Conformance, port: :meter, adapter: Lagrange.Engine.Meter.Fake
  use Lagrange.Engine.Meter.Conformance, adapter: Lagrange.Engine.Meter.Fake
end
