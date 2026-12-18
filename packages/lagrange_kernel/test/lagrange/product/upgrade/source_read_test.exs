defmodule Lagrange.Product.Upgrade.SourceReadTest do
  @moduledoc "When and how the upgrade reads a product's sources (`platform/FR-373`)."
  # Sync: node_cwd -- the upgrade reads the product from the working directory, which the test changes.
  use ExUnit.Case, async: false

  alias Lagrange.Product.Upgrade

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "lib"))
    File.mkdir_p!(Path.join(dir, "test"))
    File.write!(Path.join(dir, "lib/good.ex"), "defmodule Good do\nend\n")
    File.write!(Path.join(dir, "lib/bad.ex"), "defmodule Bad do\n")
    File.write!(Path.join(dir, "test/bad_test.exs"), "f(for x <- [1], do: %{}, x\n")
    cwd = File.cwd!()
    File.cd!(dir)
    on_exit(fn -> File.cd!(cwd) end)
    :ok
  end

  @tag scenario: "platform/FR-373/S1"
  test "no step between the two refs reads no source" do
    igniter = Upgrade.run(Igniter.new(), "from", "to", [], "no-checkout")
    assert Rewrite.sources(igniter.rewrite) == []
  end

  @tag scenario: "platform/FR-373/S2"
  test "a step that applies reads every source and names each one that does not parse" do
    error =
      assert_raise Mix.Error, fn ->
        Upgrade.run(Igniter.new(), "from", "to", [{"c0ffee", & &1}], "no-checkout")
      end

    assert error.message =~ "2 product files do not parse"
    assert error.message =~ "lib/bad.ex:"
    assert error.message =~ "test/bad_test.exs:"
    refute error.message =~ "lib/good.ex"
  end
end
