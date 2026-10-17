defmodule Axonn.Engine.Store.FakeConformanceTest do
  @moduledoc "`Axonn.Engine.Store.Fake` against the store conformance suite (`verification/FR-037`)."
  use ExUnit.Case, async: true
  use Axonn.Engine.Store.Conformance, adapter: Axonn.Engine.Store.Fake
end
