defmodule Lagrange.Hosting.Web.AiGateway.OpenAi do
  @moduledoc """
  The AI gateway in the OpenAI shape (`hosting/FR-1955`): a chat completion
  and an embeddings request translated to `Lagrange.Hosting.AiGateway`'s own
  calls and their replies translated back, so an ordinary OpenAI client
  reaches the gateway under the same token, cap and metering.
  """
  @moduledoc tier: :internal

  import Plug.Conn

  alias Lagrange.Hosting.AiGateway

  @finish %{
    "end_turn" => "stop",
    "stop_sequence" => "stop",
    "max_tokens" => "length",
    "tool_use" => "tool_calls"
  }

  @doc "Answers an OpenAI chat completion, streamed when the body asks for it."
  @spec chat(Plug.Conn.t(), String.t() | nil, map()) :: Plug.Conn.t()
  def chat(conn, token, params) do
    with {:ok, admission} <- AiGateway.admit(token),
         {:ok, messages} <- messages(params) do
      request = request(params, messages)

      meta = %{
        id: "chatcmpl-" <> Ash.UUID.generate(),
        created: System.os_time(:second),
        model: model(params["model"])
      }

      if params["stream"] == true,
        do: stream(conn, admission, request, meta, params),
        else: complete(conn, admission, request, meta)
    else
      {:error, reason} -> refuse(conn, reason)
    end
  end

  @doc "Answers an OpenAI embeddings request, as floats or as base64 when asked."
  @spec embeddings(Plug.Conn.t(), String.t() | nil, map()) :: Plug.Conn.t()
  def embeddings(conn, token, params) do
    with {:ok, inputs} <- inputs(params["input"]),
         {:ok, %{embeddings: vectors, tokens: tokens}} <- AiGateway.embeddings(token, inputs) do
      data =
        vectors
        |> Enum.with_index()
        |> Enum.map(fn {vector, index} ->
          %{
            "object" => "embedding",
            "index" => index,
            "embedding" => encode(vector, params["encoding_format"])
          }
        end)

      json(conn, 200, %{
        "object" => "list",
        "data" => data,
        "model" => AiGateway.embedding_model(),
        "usage" => %{"prompt_tokens" => tokens, "total_tokens" => tokens}
      })
    else
      {:error, reason} -> refuse(conn, reason)
    end
  end

  @doc "Any other `/v1` path: OpenAI's error object with status 404."
  @spec not_found(Plug.Conn.t()) :: Plug.Conn.t()
  def not_found(conn), do: refuse(conn, :not_found)

  defp messages(%{"messages" => [_ | _] = messages}), do: {:ok, messages}
  defp messages(_params), do: {:error, :messages_required}

  defp inputs(input) when is_binary(input), do: inputs([input])

  defp inputs([_ | _] = inputs) do
    if Enum.all?(inputs, &is_binary/1), do: {:ok, inputs}, else: {:error, :input_required}
  end

  defp inputs(_input), do: {:error, :input_required}

  defp request(params, messages) do
    {system, turns} =
      Enum.split_with(messages, &(is_map(&1) and &1["role"] in ["system", "developer"]))

    %{"messages" => turns(turns)}
    |> put_present("system", system_text(system))
    |> put_present("tools", tools(params["tools"]))
    |> put_present("tool_choice", tool_choice(params["tool_choice"]))
    |> put_present("max_tokens", params["max_completion_tokens"] || params["max_tokens"])
    |> put_present("temperature", temperature(params["temperature"]))
    |> put_present("model", params["model"])
  end

  defp turns(messages) do
    messages
    |> Enum.filter(&is_map/1)
    |> Enum.map(&turn/1)
    |> Enum.chunk_by(& &1["role"])
    |> Enum.map(fn [%{"role" => role} | _] = same ->
      %{"role" => role, "content" => Enum.flat_map(same, & &1["content"])}
    end)
  end

  defp turn(%{"role" => "tool"} = message) do
    result = %{
      "type" => "tool_result",
      "tool_use_id" => message["tool_call_id"],
      "content" => text(message["content"])
    }

    %{"role" => "user", "content" => [result]}
  end

  defp turn(%{"role" => "assistant"} = message) do
    calls = if is_list(message["tool_calls"]), do: message["tool_calls"], else: []
    uses = Enum.flat_map(calls, &tool_use/1)
    %{"role" => "assistant", "content" => blocks(message["content"]) ++ uses}
  end

  defp turn(message), do: %{"role" => "user", "content" => blocks(message["content"])}

  defp blocks(""), do: []
  defp blocks(text) when is_binary(text), do: [%{"type" => "text", "text" => text}]
  defp blocks(parts) when is_list(parts), do: Enum.flat_map(parts, &block/1)
  defp blocks(_content), do: []

  defp block(%{"type" => "text", "text" => text}) when is_binary(text) and text != "",
    do: [%{"type" => "text", "text" => text}]

  defp block(%{"type" => "image_url", "image_url" => %{"url" => "data:" <> data}}) do
    case String.split(data, ";base64,", parts: 2) do
      [media_type, encoded] ->
        source = %{"type" => "base64", "media_type" => media_type, "data" => encoded}
        [%{"type" => "image", "source" => source}]

      _unreadable ->
        []
    end
  end

  defp block(%{"type" => "image_url", "image_url" => %{"url" => url}}) when is_binary(url),
    do: [%{"type" => "image", "source" => %{"type" => "url", "url" => url}}]

  defp block(_part), do: []

  defp text(text) when is_binary(text), do: text

  defp text(parts) when is_list(parts),
    do: Enum.map_join(parts, "\n\n", fn part -> (is_map(part) && part["text"]) || "" end)

  defp text(_content), do: ""

  defp system_text([]), do: nil
  defp system_text(messages), do: Enum.map_join(messages, "\n\n", &text(&1["content"]))

  defp tool_use(%{"id" => id, "function" => %{"name" => name} = function}) do
    input =
      case Jason.decode(function["arguments"] || "") do
        {:ok, %{} = input} -> input
        _unreadable -> %{}
      end

    [%{"type" => "tool_use", "id" => id, "name" => name, "input" => input}]
  end

  defp tool_use(_call), do: []

  defp tools([_ | _] = tools) do
    for %{"function" => %{"name" => name} = function} <- tools do
      %{"name" => name, "input_schema" => function["parameters"] || %{"type" => "object"}}
      |> put_present("description", function["description"])
    end
  end

  defp tools(_tools), do: nil

  defp tool_choice("auto"), do: %{"type" => "auto"}
  defp tool_choice("none"), do: %{"type" => "none"}
  defp tool_choice("required"), do: %{"type" => "any"}

  defp tool_choice(%{"function" => %{"name" => name}}),
    do: %{"type" => "tool", "name" => name}

  defp tool_choice(_choice), do: nil

  defp temperature(value) when is_number(value), do: min(value, 1)
  defp temperature(_value), do: nil

  defp model(requested) do
    if requested in AiGateway.models(), do: requested, else: hd(AiGateway.models())
  end

  defp complete(conn, admission, request, meta) do
    case AiGateway.chat(admission, request) do
      {:ok, reply} -> json(conn, 200, completion(reply, meta))
      {:error, reason} -> refuse(conn, reason)
    end
  end

  defp completion(reply, meta) do
    calls = tool_calls(reply.tool_calls)

    message =
      %{"role" => "assistant", "content" => content(reply.text, calls)}
      |> put_present("tool_calls", calls)

    meta
    |> envelope("chat.completion")
    |> Map.merge(%{
      "choices" => [%{"index" => 0, "message" => message, "finish_reason" => finish(reply)}],
      "usage" => usage(reply.usage)
    })
  end

  defp stream(conn, admission, request, meta, params) do
    conn =
      conn
      |> put_resp_content_type("text/event-stream")
      |> put_resp_header("cache-control", "no-cache")
      |> send_chunked(200)

    ref = make_ref()
    Process.put(ref, conn)
    send_data(ref, delta(meta, %{"role" => "assistant", "content" => ""}, nil))

    result =
      AiGateway.chat(admission, request, fn {:text, text} ->
        send_data(ref, delta(meta, %{"content" => text}, nil))
      end)

    case result do
      {:ok, reply} ->
        with [_ | _] = calls <- tool_calls(reply.tool_calls) do
          indexed =
            calls |> Enum.with_index() |> Enum.map(fn {call, i} -> Map.put(call, "index", i) end)

          send_data(ref, delta(meta, %{"tool_calls" => indexed}, nil))
        end

        send_data(ref, delta(meta, %{}, finish(reply)))

        if match?(%{"stream_options" => %{"include_usage" => true}}, params) do
          meta
          |> envelope("chat.completion.chunk")
          |> Map.merge(%{"choices" => [], "usage" => usage(reply.usage)})
          |> then(&send_data(ref, &1))
        end

        send_data(ref, "[DONE]")

      {:error, reason} ->
        {_status, body} = error(reason)
        send_data(ref, body)
    end

    Process.delete(ref)
  end

  defp envelope(meta, object),
    do: %{"id" => meta.id, "object" => object, "created" => meta.created, "model" => meta.model}

  defp delta(meta, delta, finish_reason) do
    meta
    |> envelope("chat.completion.chunk")
    |> Map.put("choices", [%{"index" => 0, "delta" => delta, "finish_reason" => finish_reason}])
  end

  defp content("", [_ | _]), do: nil
  defp content(text, _calls), do: text

  defp tool_calls([_ | _] = calls) do
    Enum.map(calls, fn call ->
      %{
        "id" => call.id,
        "type" => "function",
        "function" => %{"name" => call.name, "arguments" => Jason.encode!(call.input)}
      }
    end)
  end

  defp tool_calls(_calls), do: nil

  defp finish(%{stop_reason: reason}), do: Map.get(@finish, reason, "stop")

  defp usage(usage) do
    input = usage[:input_tokens] || 0
    output = usage[:output_tokens] || 0
    %{"prompt_tokens" => input, "completion_tokens" => output, "total_tokens" => input + output}
  end

  defp encode(vector, "base64"),
    do: Base.encode64(for(value <- vector, into: <<>>, do: <<value::float-32-little>>))

  defp encode(vector, _format), do: vector

  defp put_present(map, _key, nil), do: map
  defp put_present(map, key, value), do: Map.put(map, key, value)

  defp refuse(conn, reason) do
    {status, body} = error(reason)
    json(conn, status, body)
  end

  defp error(:unknown_token) do
    error(
      401,
      "invalid_request_error",
      "invalid_api_key",
      "The AI token is not one this gateway issued."
    )
  end

  defp error({:cap_reached, resets_at}) do
    error(
      429,
      "insufficient_quota",
      "cap_reached",
      "The application's monthly AI tokens are spent; " <>
        "the cap resets at #{DateTime.to_iso8601(resets_at)}."
    )
  end

  defp error(:messages_required) do
    error(
      400,
      "invalid_request_error",
      "messages_required",
      "messages must be a non-empty list."
    )
  end

  defp error(:input_required) do
    error(
      400,
      "invalid_request_error",
      "input_required",
      "input must be a string or a non-empty list of strings."
    )
  end

  defp error({:too_many_inputs, max}),
    do: error(400, "invalid_request_error", "too_many_inputs", "At most #{max} inputs a request.")

  defp error({:input_too_large, max}) do
    error(
      413,
      "invalid_request_error",
      "input_too_large",
      "At most #{max} bytes of input a request."
    )
  end

  defp error(:not_found) do
    error(
      404,
      "invalid_request_error",
      "unknown_url",
      "This gateway serves /v1/chat/completions and /v1/embeddings."
    )
  end

  defp error(:not_configured),
    do: error(502, "api_error", "not_configured", "The gateway has no model provider configured.")

  defp error(_reason),
    do: error(502, "api_error", "unavailable", "The model provider is unavailable; try again.")

  defp error(status, type, code, message) do
    body = %{"message" => message, "type" => type, "param" => nil, "code" => code}
    {status, %{"error" => body}}
  end

  defp json(conn, status, body) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(status, Jason.encode!(body))
  end

  defp send_data(ref, data) do
    payload = if is_binary(data), do: data, else: Jason.encode!(data)

    case chunk(Process.get(ref), "data: #{payload}\n\n") do
      {:ok, conn} -> Process.put(ref, conn)
      {:error, _closed} -> :ok
    end
  end
end
