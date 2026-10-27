defmodule LagrangeAi.KnowledgeTest do
  # Sync: node_global -- LagrangeAi.Fake's script and requests are shared by the whole run.
  use ExUnit.Case, async: false

  alias LagrangeAi.Fake
  alias LagrangeAi.Knowledge

  setup do
    Fake.reset()
  end

  @refunds %{
    document: "Refunds.md",
    body: "A refund takes 14 days from the day we receive the item."
  }
  @question [%{"role" => "user", "content" => "How long does a refund take?"}]

  describe "design/FR-376: the chat answers from the owner's documents" do
    test "the found passages reach the model with their document's name, and the answer names it (S1)" do
      Fake.script([%{text: "A refund takes 14 days. (Source: Refunds.md)"}])
      asked = self()

      search = fn question ->
        send(asked, {:question, question})
        [@refunds]
      end

      assert {:ok, %{text: text, sources: ["Refunds.md"]}} =
               Knowledge.turn(@question, search: search, system: "You answer for Studio Nine.")

      assert text =~ "14 days"
      assert_received {:question, "How long does a refund take?"}

      [request] = Fake.requests()
      assert request["system"] =~ "You answer for Studio Nine."
      assert request["system"] =~ ~s(<document name="Refunds.md">)
      assert request["system"] =~ "14 days from the day we receive the item"
      assert request["system"] =~ "never present anything as coming from a document"
    end

    test "a removed document is not handed over, so the answer names no source (S2)" do
      Fake.script([%{text: "I don't have that information. Please contact us."}])

      assert {:ok, %{sources: []}} =
               Knowledge.turn(@question, search: fn _question -> [] end, system: "Be kind.")

      [request] = Fake.requests()
      assert request["system"] == "Be kind."
    end

    test "an answer that names a document it was not given claims no source" do
      Fake.script([%{text: "See Shipping.md."}])

      assert {:ok, %{sources: []}} =
               Knowledge.turn(@question, search: fn _question -> [@refunds] end)
    end

    test "a document is split between paragraphs into passages of bounded length" do
      paragraphs = for n <- 1..30, do: "Paragraph #{n}: " <> String.duplicate("word ", 40)
      passages = Knowledge.passages(Enum.join(paragraphs, "\n\n"))

      assert length(passages) > 1
      assert Enum.all?(passages, &(String.length(&1) <= 1200))

      assert Enum.join(passages, "\n\n") ==
               Enum.join(Enum.map(paragraphs, &String.trim/1), "\n\n")

      assert Knowledge.passages("  \n\n ") == []
    end
  end
end
