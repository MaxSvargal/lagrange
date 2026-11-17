defmodule LagrangeAi.ChatTest do
  # Sync: node_global -- LagrangeAi.Fake's script and the limiter are shared by the whole run.
  use ExUnit.Case, async: false

  alias LagrangeAi.Chat
  alias LagrangeAi.Fake
  alias LagrangeAi.Limiter

  setup do
    Fake.reset()
    Limiter.clear()
  end

  @tools [
    %{"name" => "list_tasks", "description" => "Tasks", "input_schema" => %{"type" => "object"}}
  ]

  test "a read tool's result is handed back to the model" do
    Fake.script([
      %{tool_calls: [%{name: "list_tasks", input: %{}}]},
      %{text: "You have one task."}
    ])

    run = fn "list_tasks", %{} -> {:result, [%{"title" => "Call Alice"}]} end

    assert {:ok, %{text: "You have one task.", proposals: []}} =
             Chat.turn([%{"role" => "user", "content" => "Tasks?"}],
               tools: @tools,
               run_tool: run,
               system: "Be brief."
             )

    assert [first, second] = Fake.requests()
    assert first["system"] == "Be brief."
    assert [%{"name" => "list_tasks"}] = first["tools"]

    assert [_question, %{"role" => "assistant"}, %{"role" => "user", "content" => [result]}] =
             second["messages"]

    assert %{"type" => "tool_result", "content" => content} = result
    assert content =~ "Call Alice"
  end

  test "a write tool is a proposal: the model is told nothing changed" do
    Fake.script([
      %{tool_calls: [%{name: "update_task", input: %{"id" => "1"}}]},
      %{text: "Confirm it."}
    ])

    proposal = %{
      "operation" => "update_task",
      "inputs" => %{"id" => "1"},
      "summary" => "Update a task"
    }

    assert {:ok, %{text: "Confirm it.", proposals: [^proposal]}} =
             Chat.turn([%{"role" => "user", "content" => "Do it"}],
               run_tool: fn _name, _input -> {:proposal, proposal} end
             )

    assert [_first, second] = Fake.requests()
    assert inspect(second["messages"]) =~ "Nothing has changed"
  end

  test "a tool that raises is an error the model reads, not a crash" do
    Fake.script([%{tool_calls: [%{name: "list_tasks", input: %{}}]}, %{text: "Sorry."}])

    assert {:ok, %{text: "Sorry."}} =
             Chat.turn([%{"role" => "user", "content" => "Tasks?"}],
               run_tool: fn _name, _input -> raise "boom" end
             )

    assert [_first, second] = Fake.requests()
    assert inspect(second["messages"]) =~ "is_error"
  end

  test "the limiter refuses past the limit and says when the window frees" do
    # The window frees an hour after the first hit, which falls between the
    # two readings around the hits, however long a loaded host takes for them.
    first = System.system_time(:second)
    assert :ok = Limiter.hit(:someone, 2, 3600)
    assert :ok = Limiter.hit(:someone, 2, 3600)
    assert {:error, %DateTime{} = at} = Limiter.hit(:someone, 2, 3600)
    last = System.system_time(:second)
    assert DateTime.to_unix(at) in (first + 3600)..(last + 3600)
    assert :ok = Limiter.hit(:someone_else, 2, 3600)
  end

  test "an unreadable limit setting is the default" do
    env = fn value -> fn "LAGRANGE_AI_TEST_LIMIT" -> value end end
    assert Limiter.setting("LAGRANGE_AI_TEST_LIMIT", 20, env.("many")) == 20
    assert Limiter.setting("LAGRANGE_AI_TEST_LIMIT", 20, env.(nil)) == 20
    assert Limiter.setting("LAGRANGE_AI_TEST_LIMIT", 20, env.("3")) == 3
  end
end
