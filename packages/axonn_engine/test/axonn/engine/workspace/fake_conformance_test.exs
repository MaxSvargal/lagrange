defmodule Axonn.Engine.Workspace.FakeConformanceTest do
  @moduledoc "`Axonn.Engine.Workspace.Fake` against the workspace conformance suite (`verification/FR-037`)."
  use ExUnit.Case, async: true
  use Axonn.Engine.Workspace.Conformance, adapter: Axonn.Engine.Workspace.Fake
end
