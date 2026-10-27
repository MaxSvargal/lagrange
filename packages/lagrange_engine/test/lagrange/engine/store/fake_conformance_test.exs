defmodule Lagrange.Engine.Store.FakeConformanceTest do
  @moduledoc "`Lagrange.Engine.Store.Fake` against the store conformance suite (`verification/FR-037`)."
  use ExUnit.Case, async: true
  use Lagrange.Ports.Conformance, port: :store, adapter: Lagrange.Engine.Store.Fake
  use Lagrange.Engine.Store.Conformance, adapter: Lagrange.Engine.Store.Fake
end
