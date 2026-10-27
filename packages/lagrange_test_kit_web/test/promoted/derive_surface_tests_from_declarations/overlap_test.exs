defmodule Lagrange.Promoted.DeriveSurfaceTestsFromDeclarations.OverlapTest do
  @moduledoc """
  `verification/FR-033/S1` -- a hand-written test carrying a derived key is
  reported beside the derived test that holds it, and an untagged
  hand-written test is not.
  """
  use ExUnit.Case, async: true

  @kit LagrangeWeb.Surface.Test
  @sign_off "Lagrange.TestKitWeb.Fixture.SignOff.sign_off"

  @tag scenario: "verification/FR-033/S1"
  @tag subject: "verification/FR-033/S1/the-overlap-registry-pairs-a-keyed-hand"
  test "the overlap registry pairs a keyed hand-written test with the derived one" do
    gate_suite = Enum.find(@kit.renderers(), &(&1.kind == :gate_ask)).suite

    derived =
      Enum.find(gate_suite.__ex_unit__().tests, fn test ->
        String.ends_with?(test.tags[:subject] || "", @sign_off <> "/fields")
      end)

    assert derived, "the gate suite holds the sign-off gate's fields test"
    key = derived.tags[:subject]

    name =
      "Axonn.Promoted.DeriveSurfaceTestsFromDeclarations.FX.HandWritten" <>
        "#{System.unique_integer([:positive])}"

    [{hand, _binary}] =
      Code.compile_string("""
      defmodule #{name} do
        use ExUnit.Case, register: false

        @tag subject: #{inspect(key)}
        test "draws the sign-off buttons", do: :ok

        test "keeps the drawer open on resize", do: :ok
      end
      """)

    duplicates = Lagrange.Examples.Overlap.duplicates([gate_suite, hand])
    assert {^key, refs} = List.keyfind(duplicates, key, 0)
    assert Enum.sort(Enum.map(refs, &elem(&1, 0))) == Enum.sort([gate_suite, hand])

    assert {hand, :"test keeps the drawer open on resize"} in Lagrange.Examples.Overlap.unkeyed([
             hand
           ])
  end
end
