defmodule Lagrange.ModelAccess.TestSupport.ApiProviderStub do
  @moduledoc """
  A `Req.Test` stub speaking the Messages API's event stream, one scripted reply
  per request, keeping what each request sent.
  """

  alias Lagrange.ModelAccess.Api

  @type reply ::
          {:text, String.t()} | {:tool, String.t(), map()} | {:status, pos_integer(), list()}

  @doc "Answers each request with the next reply. Returns the agent `requests/1` reads."
  @spec script([reply()]) :: pid()
  def script(replies) do
    {:ok, agent} = Agent.start_link(fn -> {replies, []} end)

    Req.Test.stub(Api, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)

      {n, reply} =
        Agent.get_and_update(agent, fn {[reply | rest], seen} ->
          {{length(seen) + 1, reply}, {rest, [JSON.decode!(body) | seen]}}
        end)

      answer(conn, n, reply)
    end)

    agent
  end

  @doc "What each request sent, oldest first."
  @spec requests(pid()) :: [map()]
  def requests(agent), do: agent |> Agent.get(&elem(&1, 1)) |> Enum.reverse()

  @doc "The event stream of one reply."
  @spec sse(pos_integer(), reply()) :: String.t()
  def sse(n, reply) do
    {block, delta, stop} =
      case reply do
        {:text, text} ->
          {%{type: "text", text: ""}, %{type: "text_delta", text: text}, "end_turn"}

        {:tool, name, input} ->
          {%{type: "tool_use", id: "toolu_#{n}", name: name, input: %{}},
           %{type: "input_json_delta", partial_json: JSON.encode!(input)}, "tool_use"}
      end

    [
      %{
        type: "message_start",
        message: %{
          id: "msg_#{n}",
          model: "claude-sonnet-5-5",
          usage: %{input_tokens: 100, output_tokens: 1}
        }
      },
      %{type: "content_block_start", index: 0, content_block: block},
      %{type: "content_block_delta", index: 0, delta: delta},
      %{type: "content_block_stop", index: 0},
      %{type: "message_delta", delta: %{stop_reason: stop}, usage: %{output_tokens: 10}},
      %{type: "message_stop"}
    ]
    |> Enum.map_join(&event/1)
  end

  @doc "One server-sent event."
  @spec event(map()) :: String.t()
  def event(%{type: type} = data), do: "event: #{type}\ndata: #{JSON.encode!(data)}\n\n"

  defp answer(conn, _n, {:status, status, headers}) do
    headers
    |> Enum.reduce(conn, fn {name, value}, conn ->
      Plug.Conn.put_resp_header(conn, name, value)
    end)
    |> Plug.Conn.send_resp(status, ~s({"type":"error"}))
  end

  defp answer(conn, n, reply) do
    conn
    |> Plug.Conn.put_resp_content_type("text/event-stream")
    |> Plug.Conn.send_resp(200, sse(n, reply))
  end
end
