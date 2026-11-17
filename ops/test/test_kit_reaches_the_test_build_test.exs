defmodule Ops.TestKitReachesTheTestBuildTest do
  @moduledoc """
  A package's test kit reaches a dependent product's test build
  (`testing/FR-928`, `testing/FR-1337/S2`). The scratch product of
  `Ops.TestKitBuildTest` is compiled in test, beside that module's prod build.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-928, testing/FR-1337
  # guards: a kit a dependent's test build cannot find

  alias Ops.TestSupport.ScratchProduct

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag slow: "compiles one package and its dependencies in test"
  @moduletag timeout: 1_800_000

  @tag scenario: "testing/FR-1337/S2"
  test "the test build finds the kit", %{tmp_dir: tmp} do
    ScratchProduct.scratch(tmp)

    test_ebin = ScratchProduct.build(tmp, "test")

    assert Enum.all?(ScratchProduct.kit(), &File.regular?(Path.join(test_ebin, &1))),
           inspect(File.ls!(test_ebin))
  end
end
