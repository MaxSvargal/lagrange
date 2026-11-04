defmodule Lagrange.ModelAccess.Api.Provider.OpenAICompatible do
  @moduledoc """
  An OpenAI-compatible chat completions endpoint, such as a self-hosted
  server in a chosen jurisdiction (`model-access/FR-065`, design D3). The
  base URL, the model and an optional key come from
  `OPENAI_COMPATIBLE_BASE_URL`, `OPENAI_COMPATIBLE_MODEL` and
  `OPENAI_COMPATIBLE_API_KEY`.

  The Messages-shaped body is sent as text messages: its catalog model does
  not support tool use, so no tools are offered. The reply's
  `prompt_tokens` and `completion_tokens` are its `input_tokens` and
  `output_tokens`.
  """
  @moduledoc tier: :internal
  @behaviour Lagrange.ModelAccess.Api.Provider

  alias Lagrange.ModelAccess.Credentials

  require Logger

  @receive_ms 120_000
  @stop_reasons %{"stop" => "end_turn", "length" => "max_tokens"}

  @impl true
  def messages(body, opts) do
    on_event = Keyword.get(opts, :on_event, fn _event -> :ok end)

    request =
      [
        method: :post,
        url: endpoint(),
        json: chat(body),
        headers: headers(Keyword.get(opts, :key)),
        receive_timeout: @receive_ms
      ] ++ Keyword.get(opts, :req_options, [])

    with {:ok, %{body: %{} = answer}} <- Lagrange.Http.request(:openai_compatible, request) do
      reply = reply(answer)
      if reply.text != "", do: on_event.({:text, reply.text})
      {:ok, reply}
    else
      {:error, %{kind: _kind, status: status} = error} ->
        Logger.warning("the OpenAI-compatible endpoint failed: " <> Lagrange.Http.describe(error))

        {:error, {:provider_status, status}, empty()}

      _undecodable ->
        {:error, :undecodable_reply, empty()}
    end
  end

  @impl true
  def usage(reply), do: reply.usage

  @impl true
  def unauthenticated?({:provider_status, status}) when status in [401, 403], do: true
  def unauthenticated?(_reason), do: false

  defp endpoint,
    do:
      String.trim_trailing(Credentials.get("OPENAI_COMPATIBLE_BASE_URL") || "", "/") <>
        "/chat/completions"

  defp headers(key) when is_binary(key) and key != "", do: [{"authorization", "Bearer " <> key}]
  defp headers(_none), do: []

  defp chat(body) do
    system =
      for %{"text" => text} <- List.wrap(body["system"]), text != "", do: text

    messages =
      for %{"role" => role, "content" => content} <- body["messages"] || [],
          do: %{"role" => role, "content" => text(content)}

    %{
      "model" => Credentials.get("OPENAI_COMPATIBLE_MODEL") || body["model"],
      "max_tokens" => body["max_tokens"],
      "messages" =>
        if(system == [],
          do: messages,
          else: [%{"role" => "system", "content" => Enum.join(system, "\n\n")} | messages]
        )
    }
  end

  defp text(content) when is_binary(content), do: content

  defp text(blocks) when is_list(blocks) do
    blocks
    |> Enum.flat_map(fn
      %{"type" => "text", "text" => text} -> [text]
      %{"type" => "tool_result", "content" => content} -> [text(content)]
      _other -> []
    end)
    |> Enum.join("\n\n")
  end

  defp text(_other), do: ""

  defp reply(answer) do
    choice = answer |> Map.get("choices", []) |> List.first() || %{}
    text = get_in(choice, ["message", "content"]) || ""
    usage = answer["usage"] || %{}

    %{
      id: answer["id"],
      model: answer["model"],
      text: text,
      content: if(text == "", do: [], else: [%{"type" => "text", "text" => text}]),
      usage: %{
        input_tokens: usage["prompt_tokens"] || 0,
        output_tokens: usage["completion_tokens"] || 0,
        cache_read_input_tokens: 0,
        cache_creation_input_tokens: 0
      },
      tool_calls: [],
      stop_reason: Map.get(@stop_reasons, choice["finish_reason"], choice["finish_reason"])
    }
  end

  defp empty do
    %{
      id: nil,
      model: nil,
      text: "",
      content: [],
      usage: %{
        input_tokens: 0,
        output_tokens: 0,
        cache_read_input_tokens: 0,
        cache_creation_input_tokens: 0
      },
      tool_calls: [],
      stop_reason: nil
    }
  end
end
