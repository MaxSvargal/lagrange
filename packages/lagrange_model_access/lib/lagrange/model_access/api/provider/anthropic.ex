defmodule Lagrange.ModelAccess.Api.Provider.Anthropic do
  @moduledoc """
  The one module that names Anthropic's Messages endpoint (`model-access/FR-052`,
  design D4): a streamed call read from its server-sent events. A transient
  refusal is retried until the stream begins, never after (`model-access/FR-061`).
  """
  @behaviour Lagrange.ModelAccess.Api.Provider

  require Logger

  @endpoint "https://api.anthropic.com/v1/messages"
  @version "2023-06-01"
  @max_retries 3
  @first_byte_ms 120_000

  @impl true
  def messages(body, opts) do
    on_event = Keyword.get(opts, :on_event, fn _event -> :ok end)
    headers = [{"x-api-key", Keyword.fetch!(opts, :key)}, {"anthropic-version", @version}]
    stream_begun = :atomics.new(1, [])

    into = fn {:data, data}, {req, resp} ->
      acc = Req.Response.get_private(resp, :sse, initial())

      acc =
        if resp.status == 200 do
          :atomics.put(stream_begun, 1, 1)
          feed(acc, data, on_event)
        else
          %{acc | raw: acc.raw <> data}
        end

      {:cont, {req, Req.Response.put_private(resp, :sse, acc)}}
    end

    retry = fn _request, outcome ->
      if :atomics.get(stream_begun, 1) == 0, do: transient(outcome), else: false
    end

    request =
      [
        json: Map.put(body, "stream", true),
        headers: headers,
        into: into,
        retry: retry,
        max_retries: @max_retries,
        receive_timeout: @first_byte_ms
      ] ++ Keyword.get(opts, :req_options, [])

    case Req.post(@endpoint, request) do
      {:ok, %{status: 200} = resp} ->
        acc = Req.Response.get_private(resp, :sse, initial())

        case acc.error do
          nil -> {:ok, reply(acc)}
          error -> {:error, {:provider, error}, reply(acc)}
        end

      {:ok, %{status: status} = resp} ->
        acc = Req.Response.get_private(resp, :sse, initial())
        Logger.warning("the model provider answered #{status}: #{String.slice(acc.raw, 0, 500)}")
        {:error, {:provider_status, status}, reply(acc)}

      {:error, reason} ->
        {:error, reason, reply(initial())}
    end
  end

  @impl true
  def usage(reply), do: reply.usage

  @impl true
  def unauthenticated?({:provider_status, 401}), do: true
  def unauthenticated?({:provider, %{"type" => "authentication_error"}}), do: true
  def unauthenticated?(_reason), do: false

  # ⚠️ Req's `:transient` set plus the provider's overload. Req honours `retry-after`
  # on its own only for 429 and 503.
  defp transient(%Req.Response{status: 529} = response) do
    case Req.Response.get_retry_after(response) do
      nil -> true
      delay -> {:delay, delay}
    end
  end

  defp transient(%Req.Response{status: status}), do: status in [408, 429, 500, 502, 503, 504]

  defp transient(%Req.TransportError{reason: reason}),
    do: reason in [:timeout, :econnrefused, :closed]

  defp transient(%Req.HTTPError{protocol: :http2, reason: reason}),
    do: reason in [:unprocessed, :pool_not_available]

  defp transient(_exception), do: false

  defp initial do
    %{
      buffer: "",
      raw: "",
      id: nil,
      model: nil,
      text: "",
      input: 0,
      output: 0,
      cache_read: 0,
      cache_creation: 0,
      blocks: %{},
      stop: nil,
      error: nil
    }
  end

  defp feed(acc, data, on_event) do
    {events, rest} = split_events(acc.buffer <> data)
    Enum.reduce(events, %{acc | buffer: rest}, &event(&1, &2, on_event))
  end

  defp split_events(buffer) do
    parts = String.split(buffer, ~r/\r?\n\r?\n/)
    {Enum.drop(parts, -1), List.last(parts)}
  end

  defp event(block, acc, on_event) do
    data =
      block
      |> String.split(~r/\r?\n/)
      |> Enum.flat_map(fn
        "data:" <> rest -> [String.trim_leading(rest)]
        _other -> []
      end)
      |> Enum.join("\n")

    case Jason.decode(data) do
      {:ok, decoded} -> apply_event(decoded, acc, on_event)
      {:error, _not_json} -> acc
    end
  end

  defp apply_event(%{"type" => "message_start", "message" => message}, acc, _on_event) do
    usage = message["usage"] || %{}

    input =
      (usage["input_tokens"] || 0) + (usage["cache_read_input_tokens"] || 0) +
        (usage["cache_creation_input_tokens"] || 0)

    %{
      acc
      | id: message["id"],
        model: message["model"],
        input: input,
        output: usage["output_tokens"] || acc.output,
        cache_read: usage["cache_read_input_tokens"] || 0,
        cache_creation: usage["cache_creation_input_tokens"] || 0
    }
  end

  defp apply_event(
         %{"type" => "content_block_start", "index" => index, "content_block" => block},
         acc,
         _on
       ) do
    case block do
      %{"type" => "tool_use"} ->
        tool = %{id: block["id"], name: block["name"], json: "", input: block["input"] || %{}}
        %{acc | blocks: Map.put(acc.blocks, index, tool)}

      %{"type" => type} when type in ["thinking", "redacted_thinking"] ->
        %{acc | blocks: Map.put(acc.blocks, index, %{opaque: block})}

      _text ->
        %{acc | blocks: Map.put(acc.blocks, index, %{text: block["text"] || ""})}
    end
  end

  defp apply_event(
         %{"type" => "content_block_delta", "index" => index, "delta" => delta},
         acc,
         on_event
       ) do
    case delta do
      %{"type" => "text_delta", "text" => text} ->
        on_event.({:text, text})

        %{
          acc
          | text: acc.text <> text,
            blocks: Map.update(acc.blocks, index, %{text: text}, &append_text(&1, text))
        }

      %{"type" => "thinking_delta", "thinking" => thinking} ->
        %{acc | blocks: Map.update(acc.blocks, index, %{}, &opaque(&1, "thinking", thinking))}

      %{"type" => "signature_delta", "signature" => signature} ->
        %{acc | blocks: Map.update(acc.blocks, index, %{}, &opaque(&1, "signature", signature))}

      %{"type" => "input_json_delta", "partial_json" => json} ->
        %{
          acc
          | blocks: Map.update(acc.blocks, index, %{json: json}, &%{&1 | json: &1.json <> json})
        }

      _other ->
        acc
    end
  end

  defp apply_event(%{"type" => "message_delta"} = event, acc, _on_event) do
    %{
      acc
      | stop: get_in(event, ["delta", "stop_reason"]) || acc.stop,
        output: get_in(event, ["usage", "output_tokens"]) || acc.output
    }
  end

  defp apply_event(%{"type" => "error", "error" => error}, acc, _on_event),
    do: %{acc | error: error}

  defp apply_event(_event, acc, _on_event), do: acc

  defp opaque(%{opaque: block}, key, chunk),
    do: %{opaque: Map.update(block, key, chunk, &((&1 || "") <> chunk))}

  defp opaque(block, _key, _chunk), do: block

  defp append_text(%{text: existing} = block, text), do: %{block | text: existing <> text}
  defp append_text(block, _text), do: block

  defp reply(acc) do
    blocks = Enum.sort_by(acc.blocks, &elem(&1, 0))

    tool_calls =
      Enum.flat_map(blocks, fn
        {_index, %{name: name} = tool} -> [%{id: tool.id, name: name, input: tool_input(tool)}]
        _other -> []
      end)

    content =
      Enum.flat_map(blocks, fn
        {_index, %{name: name} = tool} ->
          [%{"type" => "tool_use", "id" => tool.id, "name" => name, "input" => tool_input(tool)}]

        {_index, %{opaque: block}} ->
          [block]

        {_index, %{text: text}} when text != "" ->
          [%{"type" => "text", "text" => text}]

        _other ->
          []
      end)

    %{
      id: acc.id,
      model: acc.model,
      text: acc.text,
      content: content,
      usage: %{
        input_tokens: acc.input,
        output_tokens: acc.output,
        cache_read_input_tokens: acc.cache_read,
        cache_creation_input_tokens: acc.cache_creation
      },
      tool_calls: tool_calls,
      stop_reason: acc.stop
    }
  end

  defp tool_input(%{json: ""} = tool), do: tool.input

  defp tool_input(%{json: json}) do
    case Jason.decode(json) do
      {:ok, %{} = input} -> input
      _malformed -> %{}
    end
  end
end
