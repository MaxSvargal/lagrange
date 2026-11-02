defmodule Lagrange.Engine.Prompt.RestructureTest do
  @moduledoc """
  The restructure check for `agents/FR-294`'s moves: every string moved out of
  code into a shipped template renders the text the code sent before the move,
  whitespace aside. Each fixture under `test/fixtures/prompts/moved/` was
  recorded from the code before the move.
  """
  use ExUnit.Case, async: true

  @moduletag :prompt_restructure

  alias Lagrange.Engine.Prompt.Fragment
  alias Lagrange.Engine.Roles.OutputContract

  @dir Path.expand("../../../fixtures/prompts/moved", __DIR__)

  defp fixture(name), do: File.read!(Path.join(@dir, name <> ".txt"))

  defp same(text), do: text |> String.split() |> Enum.join(" ")

  defp assert_moved(name, text), do: assert(same(text) == same(fixture(name)))

  @tag subject: "Lagrange.Engine.Prompt.Fragment/resume-notes-changed-lead-re"
  test "the resume notes, the changed lead and the re-ask" do
    for subject <- ~w(fragment.resume.out_of_room fragment.resume.paused
                      fragment.section.changed fragment.reask),
        do: assert_moved(subject, Fragment.render(subject))
  end

  @tag subject: "Lagrange.Engine.Roles.OutputContract/reply-contract-s-words-person"
  test "the reply contract's words and the person's language" do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      :product => Lagrange.Platform.Test.NamedProduct.named("Tasks")
    })

    contract =
      OutputContract.new([{"summary", ~s("string")}, {"files", ~s(["path",\n           "more"])}])

    assert_moved("fragment.contract", OutputContract.form(contract))
    assert_moved("fragment.contract.ru", OutputContract.form(contract, "ru"))
    assert_moved("fragment.language.en", OutputContract.person_language("en"))
  end

  @tag scenario: "platform/FR-083/S5"
  test "the language fragment names the declared product" do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      :product => Lagrange.Platform.Test.NamedProduct.named("Acme")
    })

    assert OutputContract.person_language("en") =~ "reads Acme in English"
    refute OutputContract.person_language("en") =~ "Axonn"
  end
end
