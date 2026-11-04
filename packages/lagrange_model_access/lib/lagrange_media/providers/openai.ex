defmodule LagrangeMedia.Providers.OpenAI do
  @moduledoc """
  The one module that calls OpenAI's transcription endpoint
  (`model-access/FR-056`): one recorded clip in, its text out, at once, so
  `submit/2` returns the result. No word timings: the json response of the
  `gpt-4o-*-transcribe` models carries none.

  A request carries `:audio` (the bytes), `:media_type` as recorded
  (`audio/webm;codecs=opus`, `audio/mp4`, ...), `:duration` in seconds as
  the recorder measured it, and optionally `:hint`, sent as the model's
  prompt. Options: `:api_key`; `:model` (default `gpt-4o-mini-transcribe`);
  `:req_options`, merged into the request; `:http`, the client: a function
  taking those options and answering `{:ok, response}` for a 2xx, or
  `{:error, %{kind:, status:}}`.
  """
  @moduledoc tier: :public

  @behaviour LagrangeMedia.Provider

  require Logger

  alias LagrangeMedia.Cost

  @endpoint "https://api.openai.com/v1/audio/transcriptions"
  @model "gpt-4o-mini-transcribe"
  @extensions %{
    "audio/webm" => "webm",
    "audio/ogg" => "ogg",
    "audio/mp4" => "mp4",
    "audio/m4a" => "m4a",
    "audio/x-m4a" => "m4a",
    "audio/wav" => "wav",
    "audio/x-wav" => "wav"
  }

  @type error ::
          :not_configured
          | :unauthenticated
          | :too_large
          | :rate_limited
          | :out_of_credit
          | :unreachable
          | {:unusable, String.t()}

  @doc "The media types the endpoint is sent, without parameters."
  @spec media_types() :: [String.t()]
  def media_types, do: Map.keys(@extensions)

  @impl true
  def id, do: "openai"

  @impl true
  def operations, do: %{transcription: [:transcribe]}

  @impl true
  def guarantees do
    %{
      per_call_tracing: {:provided, "each clip is one request and one record"},
      consumption_measurement: {:self_reported, "the seconds of audio the recorder measured"},
      cost_basis: {:provided, "priced by the platform per second of audio"}
    }
  end

  @impl true
  def estimate(request, _opts), do: {:ok, cost(request)}

  @impl true
  def submit(request, opts) do
    case opts[:api_key] do
      key when key in [nil, ""] ->
        {:error, :not_configured}

      key ->
        with {:ok, text} <- request |> post(key, opts) |> read() do
          {:ok, {:done, %{media_type: "text/plain", text: text, words: [], cost: cost(request)}}}
        end
    end
  end

  @impl true
  def status(_ref, _opts), do: {:error, :synchronous}

  @impl true
  def cancel(_ref, _opts), do: {:error, :synchronous}

  @impl true
  def verify_webhook(_raw_body, _headers, _opts), do: {:error, :unverified}

  @impl true
  def parse_webhook(_payload, _opts), do: {:error, :synchronous}

  @impl true
  def fetch_result(%{text: text}, _opts) when is_binary(text), do: {:ok, [text]}
  def fetch_result(_result, _opts), do: {:error, :no_result}

  defp cost(request),
    do: Cost.new(:audio_second, request |> Map.get(:duration, 0) |> ceil() |> max(0))

  defp post(request, key, opts) do
    type = base_type(request.media_type)

    fields =
      [
        file:
          {request.audio,
           filename: "audio." <> Map.get(@extensions, type, "webm"), content_type: type},
        model: Keyword.get(opts, :model, @model),
        response_format: "json"
      ] ++ hint(request)

    [
      url: @endpoint,
      method: :post,
      form_multipart: fields,
      auth: {:bearer, key},
      receive_timeout: 60_000
    ]
    |> Keyword.merge(Keyword.get(opts, :req_options, []))
    |> Keyword.fetch!(opts, :http).()
  end

  defp hint(%{hint: hint}) when is_binary(hint) and hint != "", do: [prompt: hint]
  defp hint(_request), do: []

  defp base_type(media_type),
    do: media_type |> String.split(";") |> hd() |> String.trim() |> String.downcase()

  defp read({:ok, %{body: %{"text" => text}}}) when is_binary(text), do: {:ok, String.trim(text)}

  defp read({:ok, %{body: body}}) when is_binary(body) do
    case Jason.decode(body) do
      {:ok, %{"text" => text}} when is_binary(text) -> {:ok, String.trim(text)}
      _other -> {:error, {:unusable, "the provider's reply carried no text"}}
    end
  end

  defp read({:ok, _response}), do: {:error, {:unusable, "the provider's reply carried no text"}}

  defp read({:error, %{status: status}}) when status in [401, 403], do: {:error, :unauthenticated}
  defp read({:error, %{status: 413}}), do: {:error, :too_large}
  defp read({:error, %{kind: :too_large}}), do: {:error, :too_large}

  defp read({:error, %{status: 429} = error}) do
    if quota(error[:reason]) == "insufficient_quota" do
      Logger.error("transcription: the OpenAI account has no credit left")
      {:error, :out_of_credit}
    else
      {:error, :rate_limited}
    end
  end

  defp read({:error, %{kind: :unreachable} = error}) do
    Logger.warning(
      "transcription: provider unreachable: #{inspect(error[:reason] || error[:status])}"
    )

    {:error, :unreachable}
  end

  defp read({:error, %{status: status}}) when is_integer(status) do
    Logger.warning("transcription: provider answered HTTP #{status}")
    {:error, {:unusable, "the provider refused the clip (HTTP #{status})"}}
  end

  defp quota(%{"error" => %{"type" => type}}), do: type

  defp quota(body) when is_binary(body) do
    case Jason.decode(body) do
      {:ok, decoded} -> quota(decoded)
      _other -> nil
    end
  end

  defp quota(_body), do: nil
end
