defmodule Mix.Tasks.GatehouseBaseTest do
  @moduledoc "`testing/FR-1216/S1`: `mix gatehouse.base` prints the resolved ref and its source."
  # guards: Mix.Tasks.Gatehouse.Base
  use ExUnit.Case, async: true

  alias Gatehouse.Config
  alias Mix.Tasks.Gatehouse.Base

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    Config.put_scoped(:root, dir)
    Config.put_scoped(:base_env, :unset)
  end

  @tag scenario: "testing/FR-1216/S1"
  test "prints the ref and the source", %{tmp_dir: dir} do
    File.write!(Path.join(dir, ".gatehouse.exs"), ~s([base: "main"]\n))
    Base.run([])
    assert_received {:mix_shell, :info, ["base: main (from .gatehouse.exs)"]}
  end

  test "--ref and --source print one word each, for a shell to read", %{tmp_dir: dir} do
    File.write!(Path.join(dir, ".gatehouse.exs"), ~s([base: "main"]\n))
    Base.run(["--ref"])
    assert_received {:mix_shell, :info, ["main"]}
    Base.run(["--source"])
    assert_received {:mix_shell, :info, [".gatehouse.exs"]}
  end

  test "names an override of the environment", %{tmp_dir: dir} do
    File.write!(Path.join(dir, ".gatehouse.exs"), ~s([base: "main"]\n))
    Config.put_scoped(:base_env, "release")
    Base.run([])
    assert_received {:mix_shell, :info, ["base: release (from GATEHOUSE_BASE)"]}
  end

  test "an option it does not know is a usage error" do
    assert_raise Mix.Error, ~r/usage: mix gatehouse.base/, fn -> Base.run(["--nope"]) end
  end
end
