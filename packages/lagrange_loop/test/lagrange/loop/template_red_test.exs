defmodule Lagrange.Loop.TemplateRedTest do
  # protects: coding-loop/FR-10242 a test template that does not build is a red
  # of the tree naming its migration: the gate's finding and the verdict are the
  # code's, and a blocked note naming it is gated, never an environment hold.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.{Blocked, Gate, Verdict}

  @migration "priv/repo/migrations/20261220233805_add_kit_recipes.exs"
  @line "the test template does not build at #{@migration}: ** (Postgrex.Error) ERROR 42830; " <>
          "the tree is red, not the seat: fix the migration"

  test "the gate reads a template red as one migrations finding" do
    out = "lane-gate: seat 3 of resher runs tree abc\n** (RuntimeError) #{@line}\n"
    check = Gate.parse(out, 1)

    assert check.environment == nil
    assert [%{step: "migrations", message: message}] = check.findings
    assert message =~ @migration
  end

  test "the verdict is the code's and names the migration" do
    log = "** (Postgrex.Error) connection not available\n#{@line}\n"
    assert Verdict.classify(%{exit: 1, log: log}) == {:code, "template: " <> @migration}
  end

  test "a note naming a template red is gated, a template fault alone still holds" do
    red = %{kind: "product_question", on: nil, evidence: "mix test: " <> @line, text: nil}
    assert Blocked.template_red(red.evidence) == @migration
    assert Blocked.env_fault(red.evidence) == nil
    assert Blocked.harness_cause(red) == nil
    assert Blocked.check(red, "/nonexistent", "c") == :gate

    named = "seat template build failed at #{@migration}"
    assert Blocked.template_red(named) == @migration

    fault = %{
      kind: "product_question",
      on: nil,
      evidence: "test template build failed",
      text: nil
    }

    assert Blocked.template_red(fault.evidence) == nil
    assert Blocked.harness_cause(fault) == "template"
  end
end
