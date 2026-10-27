defmodule Ops.TestKitPaths do
  @moduledoc """
  The package test kits (`testing/FR-036`): `lib/lagrange/test_kit/` in a package,
  the whole of `packages/lagrange_test_kit_web/lib` and the whole of
  `packages/lagrange_test_kit/lib`. They compile in the test env only, so the scans of
  shipped `lib` code (the domain graph, context exports, source rules,
  framework subjects) leave them out.
  """

  @test_kit ~r{(^|/)packages/[^/]+/lib/lagrange/test_kit/|(^|/)packages/lagrange_test_kit_web/lib/|(^|/)packages/lagrange_test_kit/lib/}

  @doc "The pattern of a package test kit path."
  def pattern, do: @test_kit

  @doc "Whether `path`, relative or absolute, is a package test kit file."
  def test_kit?(path), do: Regex.match?(@test_kit, path)
end
