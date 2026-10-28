defmodule Lagrange.Engine.Workspace.LiveConformanceTest do
  @moduledoc """
  `Lagrange.Platform.Ports.Workspace` against the workspace conformance suite
  (`verification/FR-037`); it needs only a directory and git, so it runs on
  every push.
  """
  use ExUnit.Case, async: true

  use Lagrange.Ports.Conformance,
    port: :workspace,
    adapter: Lagrange.Platform.Ports.Workspace,
    tier: :every_push

  use Lagrange.Engine.Workspace.Conformance, adapter: Lagrange.Platform.Ports.Workspace
end
