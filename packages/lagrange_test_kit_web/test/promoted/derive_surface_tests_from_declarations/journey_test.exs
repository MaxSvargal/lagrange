defmodule Lagrange.Promoted.DeriveSurfaceTestsFromDeclarations.JourneyTest do
  @moduledoc """
  `verification/FR-034/S1` -- a journey's state comes from `given` and
  `actor`, its steps are a person's acts, and each `expect` is asserted.
  `verification/FR-034/S2` -- a failing journey names itself and the step:
  a missing action, then an `expect` that does not hold.

  The run is the fixture product's `Lagrange.TestKitWeb.Fixture.SignOff`,
  parked on `:sign_off` with the actions `approve` and `discard`.
  """
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use Lagrange.TestKitWeb.Fixture.ConnCase, async: false

  @sign_off """
    journey :signs_off do
      given run: {Lagrange.TestKitWeb.Fixture.SignOff, "minutes"}
      actor :member
      visit :run
      expect shows: [action: :approve]
      __PRESS__
      __EXPECT__
    end
  """

  defp sign_off(press, expect) do
    name =
      "Axonn.Promoted.DeriveSurfaceTestsFromDeclarations.FX.Journeys" <>
        "#{System.unique_integer([:positive])}"

    body =
      @sign_off
      |> String.replace("__PRESS__", press)
      |> String.replace("__EXPECT__", expect)

    [{module, _binary}] =
      Code.compile_string("""
      defmodule #{name} do
        use LagrangeWeb.Journey, register: false

      #{body}
      end
      """)

    module
  end

  defp only_test(module) do
    assert [test] = module.__ex_unit__().tests
    test
  end

  defp run_test(module, %{name: name}, context),
    do: apply(module, name, [Map.merge(%{module: module, test: name}, context)])

  @tag scenario: "verification/FR-034/S1"
  @tag subject: "verification/FR-034/S1/a-journey-signs-the-note-off-through-the"
  test "a journey signs the note off through the page", %{conn: conn} do
    module = sign_off("press :approve", "expect decided: :approve")

    test = only_test(module)
    assert String.starts_with?(test.tags[:subject], "journey:")
    refute test.tags[:playwright]

    run_test(module, test, %{conn: conn})
  end

  @tag scenario: "verification/FR-034/S2"
  @tag subject: "verification/FR-034/S2/a-missing-action-and-a-false-expect"
  test "a missing action and a false expect each name the journey and the step",
       %{conn: conn} do
    missing = sign_off("press :publish_now", "expect decided: :publish_now")

    error =
      assert_raise ExUnit.AssertionError, fn ->
        run_test(missing, only_test(missing), %{conn: conn})
      end

    assert error.message =~ "signs_off"
    assert error.message =~ "publish_now"
    assert error.message =~ "step 3"

    wrong = sign_off("press :approve", "expect decided: :discard")

    error =
      assert_raise ExUnit.AssertionError, fn ->
        run_test(wrong, only_test(wrong), %{conn: conn})
      end

    assert error.message =~ "signs_off"
    assert error.message =~ "step 4"
  end
end
