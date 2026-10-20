defmodule Ops.TestKitPaths do
  @moduledoc """
  The package test kits (`testing/FR-036`): `lib/axonn/test_kit/` in a package
  and the whole of `packages/axonn_test_kit_web/lib`. They compile in the test
  env only, so the scans of shipped `lib` code (the domain graph, context
  exports, source rules, framework subjects) leave them out.
  """

  @test_kit ~r{(^|/)packages/[^/]+/lib/axonn/test_kit/|(^|/)packages/axonn_test_kit_web/lib/}

  @doc "Whether `path`, relative or absolute, is a package test kit file."
  def test_kit?(path), do: Regex.match?(@test_kit, path)
end
