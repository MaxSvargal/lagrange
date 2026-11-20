defmodule LagrangeAi.FakeChatTest do
  @moduledoc "The fake gateway's chat answer, event by event, and the requests it records."
  # guards: LagrangeAi.Fake
  # Sync: node_global -- LagrangeAi.Fake's script and requests are shared by the whole run.
  use ExUnit.Case, async: false

  import Plug.Conn
  import Plug.Test

  alias LagrangeAi.Fake

  setup do
    Fake.reset()
    :ok
  end

  defp post_chat(request) do
    conn =
      :post
      |> conn("/v1/chat", Jason.encode!(request))
      |> Fake.call(Fake.init([]))

    events =
      conn.resp_body
      |> String.split("\n\n", trim: true)
      |> Enum.map(fn chunk ->
        ["event: " <> name, "data: " <> data] = String.split(chunk, "\n")
        {name, Jason.decode!(data)}
      end)

    {conn, events}
  end

  defp without_ids(events) do
    Enum.map(events, fn
      {"done", data} ->
        {"done",
         Map.update!(data, "tool_calls", fn calls -> Enum.map(calls, &Map.delete(&1, "id")) end)}

      event ->
        event
    end)
  end

  test "a text reply streams its text, then a done event with the usage and end_turn" do
    Fake.script([%{text: "Hello there."}])
    {conn, events} = post_chat(%{"messages" => [%{"role" => "user", "content" => "Hi"}]})

    assert conn.status == 200
    assert get_resp_header(conn, "content-type") == ["text/event-stream; charset=utf-8"]

    assert events == [
             {"text", %{"text" => "Hello there."}},
             {"done",
              %{
                "text" => "Hello there.",
                "tool_calls" => [],
                "usage" => %{"input_tokens" => 10, "output_tokens" => 10},
                "stop_reason" => "end_turn"
              }}
           ]
  end

  test "a tool call reply sends no text event and stops for tool use, each call with an id" do
    Fake.script([
      %{tool_calls: [%{name: "list_tasks", input: %{}}, %{name: "add", input: %{"a" => 1}}]}
    ])

    {_conn, events} = post_chat(%{"messages" => []})

    assert without_ids(events) == [
             {"done",
              %{
                "text" => "",
                "tool_calls" => [
                  %{"name" => "list_tasks", "input" => %{}},
                  %{"name" => "add", "input" => %{"a" => 1}}
                ],
                "usage" => %{"input_tokens" => 10, "output_tokens" => 10},
                "stop_reason" => "tool_use"
              }}
           ]

    [{"done", %{"tool_calls" => [first, second]}}] = events
    assert "toolu_0_" <> _ = first["id"]
    assert "toolu_1_" <> _ = second["id"]
  end

  test "past the script every reply is OK., and every request is recorded in order" do
    Fake.script([%{text: "One."}])
    first = %{"messages" => [%{"role" => "user", "content" => "a"}]}

    second = %{
      "messages" => [
        %{"role" => "user", "content" => "a"},
        %{"role" => "assistant", "content" => "One."},
        %{"role" => "user", "content" => "b"}
      ]
    }

    {_, _} = post_chat(first)
    {_, events} = post_chat(second)

    assert [
             {"text", %{"text" => "OK."}},
             {"done", %{"text" => "OK.", "stop_reason" => "end_turn"}}
           ] =
             events

    assert Fake.requests() == [first, second]
  end
end
