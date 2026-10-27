defmodule Lagrange.Engine.Tenants.FakeConformanceTest do
  @moduledoc "`Lagrange.Engine.Tenants.Fake` against the tenants conformance suite (`verification/FR-037`)."
  use ExUnit.Case, async: true
  use Lagrange.Ports.Conformance, port: :tenants, adapter: Lagrange.Engine.Tenants.Fake
  use Lagrange.Engine.Tenants.Conformance, adapter: Lagrange.Engine.Tenants.Fake
end
