defmodule Lagrange.TestKit.ScreenActionsTest do
  @moduledoc "`verification/FR-1237`: a product screen's controls answer through their actions."
  # Sync: the screen notes share one ETS table across the suite's processes.
  use ExUnit.Case, async: false

  @endpoint Lagrange.TestKitWeb.Fixture.Endpoint

  alias Lagrange.TestKitWeb.Fixture.ScreenProduct

  defp check(route) do
    LagrangeWeb.ScreenActions.check(
      route: route,
      control: "[data-action]",
      map: &ScreenProduct.control/1,
      product: ScreenProduct,
      seed: &ScreenProduct.seed/1,
      sign_in: &ScreenProduct.sign_in/3,
      endpoint: @endpoint
    )
  end

  @tag subject: "verification/FR-1237/a-sound-screen-passes"
  test "a screen whose controls follow their policies passes" do
    assert [] = check("/test/screen/sound")
  end

  @tag scenario: "verification/FR-1237/S1"
  test "a button shown to a refused actor fails" do
    failures = check("/test/screen/shown")
    assert failure = Enum.find(failures, &(&1 =~ ":viewer"))
    assert failure =~ ~s(data-action="archive")
    assert failure =~ "Ash.can? false"
  end

  @tag scenario: "verification/FR-1237/S2"
  test "a forged event is refused and changes nothing" do
    assert [failure] = check("/test/screen/forged")
    assert failure =~ ":viewer: the forged event \"archive\""
    assert failure =~ "changed #{inspect(Lagrange.TestKitWeb.Fixture.ScreenNote)}'s rows"
  end

  @tag scenario: "verification/FR-1237/S3"
  test "a button that runs another action fails" do
    failures = check("/test/screen/swapped")
    assert failure = Enum.find(failures, &(&1 =~ ":owner: pressing"))
    assert failure =~ "ran :destroy, declared :archive"
  end

  describe "as a suite" do
    use LagrangeWeb.ScreenActions,
      route: "/test/screen/sound",
      control: "[data-action]",
      map: &ScreenProduct.control/1,
      product: ScreenProduct,
      seed: &ScreenProduct.seed/1,
      sign_in: &ScreenProduct.sign_in/3
  end
end
