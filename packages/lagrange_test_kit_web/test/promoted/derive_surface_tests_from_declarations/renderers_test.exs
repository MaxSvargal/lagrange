defmodule Lagrange.Promoted.DeriveSurfaceTestsFromDeclarations.RenderersTest do
  @moduledoc """
  `verification/FR-029/S1` -- a renderer with neither a derived suite nor a
  reason is named.
  `verification/FR-029/S2` -- every derived test is keyed under `surface:`
  and none starts a browser.

  The fixture product registers one renderer, `Lagrange.TestKitWeb.Fixture.Gate`,
  for `:gate_ask`; its one gate is `Lagrange.TestKitWeb.Fixture.SignOff.sign_off`.
  """
  use ExUnit.Case, async: true

  @kit LagrangeWeb.Surface.Test
  @sign_off "Lagrange.TestKitWeb.Fixture.SignOff.sign_off"

  @tag scenario: "verification/FR-029/S1"
  @tag subject: "verification/FR-029/S1/an-uncovered-kind-and-a-silent-renderer-are"
  test "an uncovered kind and a renderer with neither suite nor reason are named" do
    renderers = @kit.renderers()

    for entry <- renderers do
      assert entry.suite != nil or (is_binary(entry.reason) and entry.reason != ""),
             "#{inspect(entry.renderer)} has neither a suite nor a reason"
    end

    assert {:error, uncovered} = @kit.completeness(renderers)
    assert {nil, :role_word} in uncovered
    refute Enum.any?(uncovered, &match?({_, :gate_ask}, &1))

    reasoned =
      for kind <- @kit.kinds() -- [:gate_ask],
          do: %{kind: kind, renderer: nil, suite: nil, reason: "the fixture draws no #{kind}"}

    assert :ok = @kit.completeness(renderers ++ reasoned)

    bare = %{kind: :gate_ask, renderer: __MODULE__, suite: nil, reason: nil}
    assert {:error, missing} = @kit.completeness([bare | renderers ++ reasoned])
    assert missing == [{__MODULE__, :gate_ask}]
  end

  @tag scenario: "verification/FR-029/S2"
  @tag subject: "verification/FR-029/S2/derived-tests-are-keyed-by-renderer-declaration"
  test "derived tests are keyed by renderer, declaration and check, and none is a browser test" do
    suites = @kit.suites()
    assert suites != []

    for suite <- suites, test <- suite.__ex_unit__().tests do
      assert "surface:" <> rest = test.tags[:subject]
      assert [_renderer, _declaration_and_check] = String.split(rest, ":", parts: 2)
      refute test.tags[:playwright], "#{inspect(suite)} #{test.name} is tagged :playwright"
    end

    gate_suite = Enum.find(@kit.renderers(), &(&1.kind == :gate_ask)).suite
    keys = Enum.map(gate_suite.__ex_unit__().tests, & &1.tags[:subject])

    for check <- ["renders", "fields"] do
      assert Enum.any?(keys, &String.ends_with?(&1, @sign_off <> "/" <> check)),
             "no #{check} test for the sign-off gate"
    end
  end
end
