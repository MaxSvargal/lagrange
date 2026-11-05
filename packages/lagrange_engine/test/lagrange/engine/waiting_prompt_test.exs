# guards: agents/FR-325, the waiting reader is told the person's language by name
defmodule Lagrange.Engine.WaitingPromptTest do
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Waiting

  defp context(snapshot) do
    %Context{
      run: %Run{scope_snapshot: snapshot},
      stage: nil,
      scope: nil,
      role_module: nil
    }
  end

  @tag subject: "Lagrange.Engine.Waiting.prompt/2/names-the-language"
  test "a run recorded in Russian asks for Russian lines, not for the locale code" do
    prompt = Waiting.prompt(context(%{"locale" => "ru"}), "a bakery site")

    assert prompt =~ "Plain spoken sentences in Russian,"
    refute prompt =~ "sentences in ru,"
  end

  @tag subject: "Lagrange.Engine.Waiting.prompt/2/falls-back-to-english"
  test "a run with no recorded locale falls back to English" do
    assert Waiting.prompt(context(%{}), "a bakery site") =~ "Plain spoken sentences in English,"
  end
end
