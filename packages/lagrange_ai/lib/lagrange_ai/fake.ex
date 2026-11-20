defmodule LagrangeAi.Fake do
  @moduledoc """
  The AI gateway for an application's tests, as a plug `Req` sends requests
  to: `config :lagrange_ai, req_options: [plug: LagrangeAi.Fake]`.

  `script/1` sets the replies to give, in order: `%{text: text}` or
  `%{tool_calls: [%{name: name, input: input}]}`. Past the script every reply
  is `"OK."`. `requests/0` lists the chat requests received, each the decoded
  JSON body. Embeddings are a fixed function of the words, so texts sharing
  words lie close. State is shared by every process of the test run;
  `reset/0` forgets it.
  """
  @moduledoc tier: :public

  @behaviour Plug

  import Plug.Conn

  @table __MODULE__
  @dimensions 1536

  @doc "Forgets the script and the requests."
  @spec reset() :: :ok
  def reset do
    :ets.delete_all_objects(table())
    :ok
  end

  @doc "The replies the next chat requests get, in order."
  @spec script([map()]) :: :ok
  def script(replies) when is_list(replies) do
    :ets.insert(table(), {:script, replies})
    :ok
  end

  @doc "The chat requests received, oldest first."
  @spec requests() :: [map()]
  def requests do
    case :ets.lookup(table(), :requests) do
      [{:requests, requests}] -> Enum.reverse(requests)
      [] -> []
    end
  end

  @doc "The embedding `embed/1` gives `text`."
  @spec embedding(String.t()) :: [float()]
  def embedding(text) do
    counts =
      text
      |> String.downcase()
      |> String.split(~r/[^\p{L}\p{N}]+/u, trim: true)
      |> Enum.frequencies_by(&:erlang.phash2(&1, @dimensions))

    norm = counts |> Map.values() |> Enum.map(&(&1 * &1)) |> Enum.sum() |> :math.sqrt()
    norm = if norm == 0, do: 1.0, else: norm

    for index <- 0..(@dimensions - 1), do: Map.get(counts, index, 0) / norm
  end

  @doc false
  def child_spec(_opts) do
    %{
      id: __MODULE__,
      start: {Agent, :start_link, [fn -> :ets.new(@table, [:named_table, :public, :set]) end]}
    }
  end

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%Plug.Conn{method: "POST"} = conn, _opts) do
    {:ok, body, conn} = read_body(conn, length: 10_000_000)
    request = Jason.decode!(body)

    case List.last(conn.path_info) do
      "chat" -> chat(conn, request)
      "embeddings" -> embeddings(conn, request)
      _other -> send_resp(conn, 404, "")
    end
  end

  def call(conn, _opts), do: send_resp(conn, 404, "")

  defp chat(conn, request) do
    :ets.insert(table(), {:requests, [request | stored(:requests)]})
    reply = next_reply()
    text = Map.get(reply, :text, "")
    tool_calls = reply |> Map.get(:tool_calls, []) |> Enum.with_index(&tool_call/2)

    conn
    |> put_resp_content_type("text/event-stream")
    |> send_resp(200, Enum.map_join(events(text, tool_calls), &event/1))
  end

  defp next_reply do
    case stored(:script) do
      [next | rest] ->
        :ets.insert(table(), {:script, rest})
        next

      [] ->
        %{text: "OK."}
    end
  end

  defp tool_call(call, index) do
    %{
      "id" => "toolu_#{index}_#{System.unique_integer([:positive])}",
      "name" => call.name,
      "input" => call.input
    }
  end

  defp events(text, tool_calls) do
    if(text == "", do: [], else: [{"text", %{"text" => text}}]) ++
      [
        {"done",
         %{
           "text" => text,
           "tool_calls" => tool_calls,
           "usage" => %{"input_tokens" => 10, "output_tokens" => 10},
           "stop_reason" => if(tool_calls == [], do: "end_turn", else: "tool_use")
         }}
      ]
  end

  defp event({name, data}), do: "event: #{name}\ndata: #{Jason.encode!(data)}\n\n"

  defp embeddings(conn, %{"input" => inputs}) when is_list(inputs) do
    body = %{
      "embeddings" => Enum.map(inputs, &embedding(to_string(&1))),
      "tokens" => length(inputs)
    }

    conn
    |> put_resp_content_type("application/json")
    |> send_resp(200, Jason.encode!(body))
  end

  defp embeddings(conn, _request), do: send_resp(conn, 400, ~s({"error":"input_required"}))

  defp stored(key) do
    case :ets.lookup(table(), key) do
      [{^key, value}] -> value
      [] -> []
    end
  end

  defp table, do: @table
end
