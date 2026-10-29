defmodule Axonn.Promoted.QuarantineSeedFlipsAndKeyTheStudioWorld.QuarantineRowsTest do
  @moduledoc "`testing/FR-050/S3`: every suite of this tree holds a quarantine row and is within it."
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)
  @dirs ~w(packages/lagrange_engine packages/lagrange_model_access packages/lagrange_kernel packages/lagrange_billing packages/lagrange_storage packages/lagrange_platform packages/lagrange_resource)

  @tag subject: "testing/FR-050/S3/every-app-package-holds-quarantine-row"
  test "every app and package holds a quarantine row and is within it" do
    for dir <- @dirs do
      path = Path.join(@root, dir)

      assert Gatehouse.Tests.SuiteChecks.ceilings(path)["quarantine"],
             "#{dir}/test.ceiling has no quarantine row"

      assert {:ok, []} = Gatehouse.Tests.Quarantine.check(path), dir
    end
  end
end
