defmodule Ops.TestKitBuildTest do
  @moduledoc """
  A package's test kit reaches no production build of a dependent product
  (`testing/FR-928`, `testing/FR-1337/S1`). A scratch project stands in for
  the product: it depends on one package by path and is compiled in prod;
  `Ops.TestKitReachesTheTestBuildTest` compiles it in test, beside this one.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-928, testing/FR-1337
  # guards: a kit that compiles into a dependent's production build

  alias Ops.TestSupport.ScratchProduct

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag slow: "compiles one package and its dependencies in prod"
  @moduletag timeout: 1_800_000

  @tag subject: ["testing/FR-928/S3", "testing/FR-1337/S1"]
  test "the production build holds none of the kit", %{tmp_dir: tmp} do
    ScratchProduct.scratch(tmp)

    prod_ebin = ScratchProduct.build(tmp, "prod")
    assert File.dir?(prod_ebin)
    assert File.regular?(Path.join(prod_ebin, "lagrange_resource.app"))
    assert Enum.all?(ScratchProduct.kit(), &(not File.exists?(Path.join(prod_ebin, &1))))
    assert Path.wildcard(Path.join(prod_ebin, "Elixir.Lagrange.TestKit*")) == []
  end
end
