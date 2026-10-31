defmodule LagrangeAi.Gateway do
  @moduledoc """
  The application's one door to a model: the platform's AI gateway at
  `LAGRANGE_AI_GATEWAY`, reached with the application's own `LAGRANGE_AI_TOKEN`
  (`metering/FR-028`). The application never holds a provider's key.

  `config :lagrange_ai, req_options: [plug: LagrangeAi.Fake]` answers from the
  fake instead, as an application's tests do.
  """
  require Logger

  @receive_timeout 120_000

  @type reply :: %{
          text: String.t(),
          tool_calls: [%{id: String.t(), name: String.t(), input: map()}],
          usage: map()
        }
  @type failure :: {:cap_reached, DateTime.t()} | :not_configured | :unavailable

  @doc """
  Sends `request`, an Anthropic Messages body, and calls `on_text.(chunk)`
  as the reply streams.
  """
  @spec chat(map(), (String.t() -> term())) :: {:ok, reply()} | {:error, failure()}
  def chat(request, on_text \\ fn _text -> :ok end) do
    with {:ok, options} <- options() do
      into = fn {:data, data}, {req, resp} ->
        acc = Req.Response.get_private(resp, :sse, %{buffer: "", done: nil, error: nil, raw: ""})

        acc =
          if resp.status == 200,
            do: feed(acc, data, on_text),
            else: %{acc | raw: acc.raw <> data}

        {:cont, {req, Req.Response.put_private(resp, :sse, acc)}}
      end

      body = Map.put(request, "stream", true)

      case Req.post(options ++ [url: "/chat", json: body, into: into]) do
        {:ok, %{status: 200} = resp} ->
          case Req.Response.get_private(resp, :sse) do
            %{done: %{} = done} -> {:ok, reply(done)}
            %{error: %{} = error} -> {:error, failure(error)}
            _incomplete -> {:error, :unavailable}
          end

        {:ok, %{status: status} = resp} ->
          raw = (Req.Response.get_private(resp, :sse) || %{raw: ""}).raw
          {:error, refusal(status, decode(raw))}

        {:error, reason} ->
          Logger.warning("the AI gateway could not be reached: #{inspect(reason)}")
          {:error, :unavailable}
      end
    end
  end

  @doc "The embeddings of `inputs`, in order."
  @spec embed([String.t()]) :: {:ok, [[float()]]} | {:error, failure()}
  def embed([]), do: {:ok, []}

  def embed(inputs) when is_list(inputs) do
    with {:ok, options} <- options() do
      case Req.post(options ++ [url: "/embeddings", json: %{"input" => inputs}]) do
        {:ok, %{status: 200, body: %{"embeddings" => embeddings}}} when is_list(embeddings) ->
          {:ok, embeddings}

        {:ok, %{status: status, body: body}} ->
          {:error, refusal(status, body)}

        {:error, reason} ->
          Logger.warning("the AI gateway could not be reached: #{inspect(reason)}")
          {:error, :unavailable}
      end
    end
  end

  defp options do
    extra = Application.get_env(:lagrange_ai, :req_options, [])
    token = System.get_env("LAGRANGE_AI_TOKEN") || System.get_env("AXONN_AI_TOKEN")
    base = System.get_env("LAGRANGE_AI_GATEWAY") || System.get_env("AXONN_AI_GATEWAY")

    cond do
      Keyword.has_key?(extra, :plug) ->
        {:ok, [base_url: base || "http://gateway.test/v1", retry: false] ++ extra}

      present?(token) and present?(base) ->
        {:ok,
         [
           base_url: base,
           auth: {:bearer, token},
           retry: false,
           receive_timeout: @receive_timeout
         ] ++ extra}

      true ->
        {:error, :not_configured}
    end
  end

  defp present?(value), do: is_binary(value) and value != ""

  defp feed(acc, data, on_text) do
    {events, buffer} = split(acc.buffer <> data)
    Enum.reduce(events, %{acc | buffer: buffer}, &event(&1, &2, on_text))
  end

  defp split(buffer) do
    parts = String.split(buffer, ~r/\r?\n\r?\n/)
    {Enum.drop(parts, -1), List.last(parts)}
  end

  defp event(block, acc, on_text) do
    lines = String.split(block, ~r/\r?\n/)
    name = Enum.find_value(lines, fn line -> field(line, "event:") end)
    data = lines |> Enum.map(&field(&1, "data:")) |> Enum.reject(&is_nil/1) |> Enum.join("\n")

    case {name, decode(data)} do
      {"text", %{"text" => text}} when is_binary(text) ->
        on_text.(text)
        acc

      {"done", %{} = done} ->
        %{acc | done: done}

      {"error", %{} = error} ->
        %{acc | error: error}

      _other ->
        acc
    end
  end

  defp field(line, prefix) do
    if String.starts_with?(line, prefix),
      do: line |> String.replace_prefix(prefix, "") |> String.trim_leading()
  end

  defp decode(""), do: nil

  defp decode(data) when is_binary(data) do
    case Jason.decode(data) do
      {:ok, decoded} -> decoded
      {:error, _reason} -> nil
    end
  end

  defp decode(data), do: data

  defp reply(done) do
    %{
      text: done["text"] || "",
      tool_calls:
        for %{"name" => name} = call <- List.wrap(done["tool_calls"]) do
          %{id: call["id"] || name, name: name, input: call["input"] || %{}}
        end,
      usage: done["usage"] || %{}
    }
  end

  defp refusal(429, %{"error" => "cap_reached"} = body), do: failure(body)
  defp refusal(_status, %{"error" => "not_configured"}), do: :not_configured
  defp refusal(401, _body), do: :not_configured

  defp refusal(status, body) do
    Logger.warning("the AI gateway answered #{status}: #{inspect(body)}")
    :unavailable
  end

  defp failure(%{"error" => "cap_reached", "resets_at" => at}) when is_binary(at) do
    case DateTime.from_iso8601(at) do
      {:ok, resets_at, _offset} -> {:cap_reached, resets_at}
      _unreadable -> :unavailable
    end
  end

  defp failure(%{"error" => "not_configured"}), do: :not_configured
  defp failure(_error), do: :unavailable
end
