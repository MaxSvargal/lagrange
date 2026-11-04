defmodule Lagrange.TestKit.Surface.ScreenTest do
  @moduledoc "Every declared screen action is tested without a hand-written test (`testing/FR-1013`)."
  use Lagrange.TestKitWeb.Fixture.ConnCase, async: true

  @kit LagrangeWeb.Surface.Test

  @tag scenario: "testing/FR-1013/S1"
  test "a declared action is found, runs for an allowed actor and is absent for a refused one" do
    subjects = Enum.map(@kit.tests(:screen), &elem(&1, 0))
    assert "surface:screen:crates/archive" in subjects

    suite = Enum.find(@kit.renderers(), &(&1.kind == :screen)).suite
    keys = Enum.map(suite.__ex_unit__().tests, & &1.tags[:subject])
    assert "surface:screen:crates/archive" in keys

    assert :ok = @kit.check(:screen, "crates", :archive)
  end

  test "an action no screen declares is named" do
    assert {:error, message} = @kit.check(:screen, "crates", :burn)
    assert message =~ "crates/burn"
  end

  @tag subject: "LagrangeWeb.Surface.Test.completeness/2/screen-only-with-screens"
  test "a product with no screen needs no :screen entry, and one with a screen does" do
    reasoned =
      for kind <- @kit.kinds() -- [:screen],
          do: %{kind: kind, renderer: nil, suite: nil, reason: "draws no #{kind}"}

    assert :ok = @kit.completeness(reasoned, false)
    assert {:error, [{nil, :screen}]} = @kit.completeness(reasoned, true)
    assert {:error, [{nil, :screen}]} = @kit.completeness(reasoned)
  end
end
