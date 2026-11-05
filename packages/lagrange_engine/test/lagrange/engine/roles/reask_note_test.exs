# guards: the re-ask note matches how the role was asked to reply
defmodule Lagrange.Engine.Roles.ReaskNoteTest do
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Roles.Base
  alias Lagrange.Engine.Roles.Context

  defp context(reply),
    do: %Context{run: nil, stage: nil, scope: nil, role_module: nil, reply: reply}

  @tag subject: "Lagrange.Engine.Roles.Base.reask_unreadable/4/schema-asks-for-the-tool"
  test "a schema role is asked again for the StructuredOutput tool, not for JSON text" do
    assert {:reask, prompt} =
             Base.reask_unreadable(context(:schema), "Plan it.", :no_structured_output, "")

    assert prompt =~ "Plan it.\n\n"
    assert prompt =~ "StructuredOutput tool"
    refute prompt =~ "JSON object"
  end

  @tag subject: "Lagrange.Engine.Roles.Base.reask_unreadable/4/text-asks-for-json"
  test "a text role is asked again for the JSON object" do
    assert {:reask, prompt} = Base.reask_unreadable(context(:text), "Plan it.", :not_json, "x")
    assert prompt =~ "JSON object"
  end
end
