defmodule Axonn.Promoted.KitRunsTheTestDatabase.PackageDatabasesTest do
  @moduledoc "`testing/FR-063/S1` and `testing/FR-006/S2`: every package suite's database comes from the test kit."
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)
  @packages ~w(lagrange_resource lagrange_platform lagrange_engine lagrange_model_access)

  defp read(path), do: File.read!(Path.join(@root, path))

  @tag scenario: "testing/FR-063/S1"
  test "each framework package starts its database through the kit and names no app path" do
    for package <- @packages do
      helper = read("packages/#{package}/test/test_helper.exs")
      assert helper =~ ~r/LagrangeTestKit\.start\(.*migrations:/s, package
      refute read("packages/#{package}/mix.exs") =~ ~r{\.\./\.\./apps/|"apps/}, package
    end
  end

  @tag scenario: "testing/FR-006/S2"
  @tag timeout: 600_000
  test "the resource kernel's suite passes with no database variable set" do
    env =
      for name <-
            ~w(DATABASE_URL AXONN_DB_HOST AXONN_DB_PORT AXONN_TEST_DB_HOST AXONN_TEST_DB_PORT),
          do: {name, nil}

    {out, status} =
      System.cmd("mix", ["test"],
        cd: Path.join(@root, "packages/lagrange_resource"),
        env: [{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", Path.join(@root, "deps")} | env],
        stderr_to_stdout: true
      )

    assert status == 0, out
  end
end
