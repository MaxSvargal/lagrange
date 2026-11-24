defmodule Gatehouse.LadderCheckTest do
  # protects: gates/FR-058, a mix.exs that loads gate code with Code.require_file
  use ExUnit.Case, async: true

  alias Mix.Tasks.Gatehouse.Ladder

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "gates/FR-058/S2"
  test "gates/FR-058/S2 a require_file in mix.exs fails the check naming its line", %{
    tmp_dir: dir
  } do
    File.write!(Path.join(dir, "mix.exs"), """
    Code.require_file("deps/gatehouse/priv/mix/gate_slot.exs", __DIR__)
    defmodule Shop.MixProject do
      use Mix.Project
      def project, do: [app: :shop, version: "0.1.0"]
    end
    """)

    assert_raise Mix.Error, ~r/mix\.exs:1: .*Code\.require_file/, fn ->
      Ladder.check!(Path.join(dir, "mix.exs"))
    end
  end
end
