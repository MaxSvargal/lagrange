defmodule LagrangeHost.OldUnitNamesTest do
  @moduledoc "`deployment/FR-288`: no package role keeps a window row for a product's old units."
  use ExUnit.Case, async: true

  @baseline Path.expand("../../../ops/baselines/old_names.tsv", __DIR__)

  @tag scenario: "deployment/FR-288/S1"
  test "no old_names row names a host role file for the old units" do
    rows =
      for line <- File.stream!(@baseline),
          [path, _, reason | _] <- [String.split(line, "\t")],
          String.starts_with?(path, "packages/lagrange_host/priv/ansible/roles/"),
          reason =~ "the old-name links and units a converge removes",
          do: path

    assert rows == []
  end
end
