defmodule Ops.ShipCheckoutTest do
  @moduledoc """
  `coding-loop/FR-12438`: `mix lagrange.ship` lands the checkout it is run in,
  whatever directory its build was compiled in.
  """
  # Sync: the working directory is the machine's.
  use ExUnit.Case, async: false

  # protects: coding-loop/FR-12438

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "coding-loop/FR-12438/S4"
  test "the landing is of the checkout the command stands in", %{tmp_dir: dir} do
    {_, 0} = System.cmd("git", ["init", "-q", "-b", "main", dir])

    error =
      File.cd!(dir, fn ->
        assert_raise Mix.Error, fn -> Mix.Tasks.Lagrange.Ship.run(["lane/one"]) end
      end)

    assert error.message =~ "fetch origin failed in"
    assert error.message =~ Path.basename(dir)
  end
end
