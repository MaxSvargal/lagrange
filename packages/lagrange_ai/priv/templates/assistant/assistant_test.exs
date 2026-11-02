defmodule MyAppWeb.AssistantTest do
  use ExUnit.Case, async: true

  test "the chat's own records are never a tool" do
    names =
      Enum.map(MyApp.Assistant.tools(%{user: %{id: "someone"}, visitor_id: "v"}), & &1["name"])

    refute "list_chat_conversations" in names
    refute "list_chat_messages" in names
  end

  test "a question with nothing searchable gets no passages" do
    assert MyApp.Assistant.passages(%{user: nil}, nil) == []
  end

  test "a tool the application does not have is an error the model reads" do
    assert {:error, _} = MyApp.Assistant.run(%{user: nil}, "list_chat_messages", %{})
    assert {:error, _} = MyApp.Assistant.run(%{user: nil}, "drop_everything", %{})
  end
end
