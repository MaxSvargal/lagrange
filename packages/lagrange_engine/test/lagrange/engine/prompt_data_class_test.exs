defmodule Lagrange.Engine.PromptDataClassTest do
  @moduledoc """
  `model-access/FR-064/S3`: a prompt variable bound to an attribute marked
  `sensitive?` is `:personal`, and renders only for a call whose `sends`
  lists `:personal`; otherwise rendering fails naming the variable and the
  class.
  """

  use ExUnit.Case, async: true

  alias Lagrange.Engine.Test.Counterparty

  @counterparty %{"name" => "Roga i Kopyta", "phone" => "+7 900 000-00-00"}

  describe "model-access/FR-064/S3: an undeclared class does not render" do
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "model-access/FR-064/S3"
    test "a call that sends nothing fails on a counterparty's phone, naming it and :personal",
         %{tmp_dir: tmp} do
      role = role!(tmp, "Call {{ counterparty.phone }}\n", [])

      error = assert_raise ArgumentError, fn -> role.sent(counterparty: @counterparty) end
      assert Exception.message(error) =~ "`counterparty.phone`"
      assert Exception.message(error) =~ ":personal"
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "model-access/FR-064/S3/loop"
    test "a loop over counterparties carries the class to its variable", %{tmp_dir: tmp} do
      role = role!(tmp, "{% for c in counterparty %}{{ c.phone }}{% endfor %}\n", [])

      error = assert_raise ArgumentError, fn -> role.sent(counterparty: [@counterparty]) end
      assert Exception.message(error) =~ "`c.phone`"
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "model-access/FR-064/S3/attribute-source"
    test "a variable sourced from one attribute takes its class", %{tmp_dir: tmp} do
      role = role!(tmp, "Call {{ phone }}\n", [], phone: {Counterparty, :phone})

      error = assert_raise ArgumentError, fn -> role.sent(phone: "+7") end
      assert Exception.message(error) =~ "`phone`"
    end
  end

  describe "model-access/FR-064: a declared class, or no class, renders" do
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "model-access/FR-064/declared-class-renders"
    test "a call that sends :personal renders the phone", %{tmp_dir: tmp} do
      role = role!(tmp, "Call {{ counterparty.phone }}\n", plan: [:personal])
      assert role.sent(counterparty: @counterparty) == "Call +7 900 000-00-00\n"
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "model-access/FR-064/unclassified-renders"
    test "an unclassified attribute renders for a call that sends nothing", %{tmp_dir: tmp} do
      role = role!(tmp, "Hello {{ counterparty.name }}\n", [])
      assert role.sent(counterparty: @counterparty) == "Hello Roga i Kopyta\n"
    end
  end

  defp role!(tmp, method, sends, variables \\ [counterparty: Counterparty]) do
    File.mkdir_p!(Path.join(tmp, "fixture"))
    File.write!(Path.join([tmp, "fixture", "identity.md"]), "You are the Fixture.\n")
    File.write!(Path.join([tmp, "fixture", "method.md"]), "<!-- prompt: plan -->\n" <> method)

    name = :"Elixir.Lagrange.Engine.PromptDataClassTest.Role#{System.unique_integer([:positive])}"

    Code.compile_string(
      """
      defmodule #{inspect(name)} do
        use Lagrange.Engine.Roles.Method,
          dir: "fixture",
          variables: [plan: #{inspect(variables)}],
          sends: #{inspect(sends)},
          slots: [plan: []]
        def sent(assigns), do: plan_prompt(%{prompt: nil}, assigns)
      end
      """,
      Path.join(tmp, "fixture.ex")
    )

    name
  end
end
