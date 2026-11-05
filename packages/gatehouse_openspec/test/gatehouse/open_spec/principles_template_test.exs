# guards: platform/FR-215, the shipped principles template is product-neutral
defmodule Gatehouse.OpenSpec.PrinciplesTemplateTest do
  use ExUnit.Case, async: true

  @template Path.expand("../../../priv/openspec/principles.md", __DIR__)

  # The products and harness that build on Lagrange; the template is copied
  # into each of them, so it names none.
  @products ~w(Axonn RESHER Reelsberry pawl)

  # Every task the template may name: Lagrange's own, Ash's, and the
  # aliases every product has. A new name is added here on purpose.
  @tasks ~w(precommit prepush openspec.check ash.codegen gatehouse.mutate)

  @tag scenario: "platform/FR-215/S1"
  test "the shipped principles template names no product" do
    text = File.read!(@template)

    for product <- @products do
      refute text =~ ~r/\b#{product}\b/i, "the template names #{product}"
    end
  end

  @tag scenario: "platform/FR-215/S2"
  test "every mix task the template names ships with Lagrange or is a product convention" do
    named =
      for [_, name] <- Regex.scan(~r/`mix ([a-z][\w.]*)/, File.read!(@template)),
          uniq: true,
          do: name

    assert named != []
    assert named -- @tasks == []
  end
end
