defmodule Lagrange.Engine.Workspace.FakeConformanceTest do
  @moduledoc "`Lagrange.Engine.Workspace.Fake` against the workspace conformance suite (`verification/FR-037`)."
  use ExUnit.Case, async: true
  use Lagrange.Ports.Conformance, port: :workspace, adapter: Lagrange.Engine.Workspace.Fake
  use Lagrange.Engine.Workspace.Conformance, adapter: Lagrange.Engine.Workspace.Fake
end
