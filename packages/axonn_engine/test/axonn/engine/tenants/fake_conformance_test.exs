defmodule Axonn.Engine.Tenants.FakeConformanceTest do
  @moduledoc "`Axonn.Engine.Tenants.Fake` against the tenants conformance suite (`verification/FR-037`)."
  use ExUnit.Case, async: true
  use Axonn.Engine.Tenants.Conformance, adapter: Axonn.Engine.Tenants.Fake
end
