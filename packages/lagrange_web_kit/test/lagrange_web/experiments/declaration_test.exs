defmodule LagrangeWeb.Experiments.DeclarationTest do
  @moduledoc "A product declares experiments and flags in code; a bad one stops the boot (`web-shell/FR-1950`)."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias LagrangeWeb.Experiments.Config

  defmodule Abc do
    use LagrangeWeb.Experiments.Declaration,
      key: :abc,
      variants: [a: 3334, b: 3333, c: 3333],
      control: :a,
      goals: [:brief]
  end

  defmodule Preview do
    use LagrangeWeb.Experiments.Declaration, key: :preview, flag: true, rollout: 2000
  end

  defmodule AbcAgain do
    use LagrangeWeb.Experiments.Declaration,
      key: :abc,
      variants: [a: 5000, b: 5000],
      control: :a
  end

  defmodule Short do
    use LagrangeWeb.Experiments.Declaration,
      key: :short,
      variants: [a: 5000, b: 4999],
      control: :a
  end

  defmodule Outside do
    use LagrangeWeb.Experiments.Declaration,
      key: :outside,
      variants: [a: 5000, b: 5000],
      control: :z
  end

  defmodule Spaced do
    use LagrangeWeb.Experiments.Declaration,
      key: :spaced,
      variants: [a: 5000, "Big Blue": 5000],
      control: :a
  end

  defp boot(declarations) do
    with_config(:lagrange_web_kit, [{LagrangeWeb.Experiments, [declarations: declarations]}])
    LagrangeWeb.Extension.boot_checks()[:experiments].()
  end

  @tag scenario: "web-shell/FR-1950/S1"
  test "a valid A/B/C declaration boots and is listed with its three variants" do
    assert boot([Abc, Preview]) == :ok

    assert [abc, preview] = Config.declarations()
    assert abc.key == :abc
    assert abc.variants == [a: 3334, b: 3333, c: 3333]
    assert abc.control == :a
    assert abc.goals == [:brief]
    assert preview.variants == [off: 8000, on: 2000]
    assert preview.control == :off
    assert preview.flag
  end

  @tag scenario: "web-shell/FR-1950/S2"
  test "each fault stops the boot with the declaring module's name and the fault" do
    rows = [
      {[Abc, AbcAgain], "AbcAgain", "key :abc is already declared by"},
      {[Short], "Short", "weights sum to 9999, not 10000"},
      {[Outside], "Outside", "control :z is not one of its variants"},
      {[Spaced], "Spaced", ~s(variant :"Big Blue" is not a lowercase identifier)}
    ]

    for {declarations, module, fault} <- rows do
      assert {:error, message} = boot(declarations)
      assert message =~ "LagrangeWeb.Experiments.DeclarationTest.#{module}: "
      assert message =~ fault
    end
  end
end
