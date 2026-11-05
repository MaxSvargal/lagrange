defmodule Ops.StarterTiersTest do
  use ExUnit.Case, async: true

  @tag subject: "platform/FR-088/the-starter-names-no-untagged-module"
  test "a starter file naming an untagged or internal module is reported, a published one is not" do
    files = %{
      "lib/my_app/a.ex" => """
      defmodule MyApp.A do
        alias Fw.{Bare, Kit, Open}
        def x, do: {Bare.x(), Kit.x(), Open.x(), Fw.Inner.x()}
      end
      """
    }

    tiers = %{
      Fw.Bare => :untagged,
      Fw.Kit => :extension,
      Fw.Open => :public,
      Fw.Inner => :internal
    }

    assert Enum.sort(Ops.Starter.internal_references(files, tiers)) ==
             [{"lib/my_app/a.ex", Fw.Bare}, {"lib/my_app/a.ex", Fw.Inner}]
  end
end
