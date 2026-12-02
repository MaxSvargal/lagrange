defmodule LagrangeMedia.Providers.Gemini do
  @moduledoc """
  The one module that calls Google's Gemini API (`model-access/FR-036`,
  `FR-045`): `generateContent` with image output, for one prompt and at most
  one source image. It answers at once, so `submit/2` returns the result.

  A request carries `:model`, `:prompt`, `:size`, `:aspect` and optionally
  `:source`, `{media_type, bytes}`. Options: `:api_key`; `:req_options`,
  merged into the request; `:http`, the client: a function taking those
  options and answering `{:ok, response}` for a 2xx, or `{:error, %{status:}}`
  / `{:error, %{kind: :unreachable}}`.
  """
  @moduledoc tier: :public

  @behaviour LagrangeMedia.Provider

  require Logger

  alias LagrangeMedia.Cost

  @endpoint "https://generativelanguage.googleapis.com/v1beta/models"
  @aspects ~w(1:1 2:3 3:2 3:4 4:3 4:5 5:4 9:16 16:9 21:9)
  @declining ~w(SAFETY IMAGE_SAFETY PROHIBITED_CONTENT BLOCKLIST SPII RECITATION IMAGE_PROHIBITED_CONTENT)
  @image_tokens %{"1K" => 1120, "2K" => 1120, "4K" => 2000}

  @type error ::
          :not_configured | :unreachable | {:declined, String.t()} | {:unusable, String.t()}

  @doc "The aspect ratios the provider makes."
  @spec aspects() :: [String.t()]
  def aspects, do: @aspects

  @impl true
  def id, do: "gemini"

  @impl true
  def operations, do: %{image: [:generate]}

  @impl true
  def guarantees do
    %{
      per_call_tracing: {:provided, "each generation is one request and one record"},
      consumption_measurement:
        {:provided, "the provider's token counts on the reply the platform read"},
      cost_basis: {:provided, "priced by the platform from the image model's prices and markup"}
    }
  end

  @impl true
  def estimate(request, _opts),
    do: {:ok, Cost.new(:image_output_tokens, Map.get(@image_tokens, request[:size], 2000))}

  @impl true
  def submit(request, opts) do
    case opts[:api_key] do
      key when key in [nil, ""] ->
        {:error, :not_configured}

      key ->
        with {:ok, reply} <- request |> post(key, opts) |> read() do
          {:ok, {:done, reply}}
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
  def fetch_result(%{bytes: bytes}, _opts) when is_binary(bytes), do: {:ok, [bytes]}
  def fetch_result(_result, _opts), do: {:error, :no_result}

  defp post(request, key, opts) do
    [
      url: "#{@endpoint}/#{request.model}:generateContent",
      method: :post,
      json: body(request),
      headers: [{"x-goog-api-key", key}],
      receive_timeout: 120_000
    ]
    |> Keyword.merge(Keyword.get(opts, :req_options, []))
    |> Keyword.fetch!(opts, :http).()
  end

  defp body(request) do
    %{
      "contents" => [%{"role" => "user", "parts" => parts(request)}],
      "generationConfig" => %{
        "responseModalities" => ["TEXT", "IMAGE"],
        "imageConfig" => %{"aspectRatio" => request.aspect, "imageSize" => request.size}
      }
    }
  end

  defp parts(%{source: {media_type, bytes}} = request),
    do: [
      %{"text" => request.prompt},
      %{"inline_data" => %{"mime_type" => media_type, "data" => Base.encode64(bytes)}}
    ]

  defp parts(request), do: [%{"text" => request.prompt}]

  defp read({:ok, %{body: %{} = body}}), do: reply(body)

  defp read({:ok, %{body: body}}) do
    case Jason.decode(body) do
      {:ok, %{} = decoded} -> reply(decoded)
      _other -> {:error, {:unusable, "the provider's reply was not JSON"}}
    end
  end

  defp read({:error, %{status: status}})
       when is_integer(status) and (status == 429 or status >= 500),
       do: {:error, :unreachable}

  defp read({:error, %{kind: :unreachable} = error}) do
    Logger.warning("image generation: provider unreachable: #{inspect(error[:reason])}")
    {:error, :unreachable}
  end

  defp read({:error, %{status: status}}) when is_integer(status) do
    Logger.warning("image generation: provider answered HTTP #{status}")
    {:error, {:unusable, "the provider refused the request (HTTP #{status})"}}
  end

  defp reply(%{"promptFeedback" => %{"blockReason" => reason}}) when is_binary(reason),
    do: {:error, {:declined, reason}}

  defp reply(body) do
    candidate = body |> Map.get("candidates", []) |> List.first() || %{}
    parts = get_in(candidate, ["content", "parts"]) || []

    case Enum.find_value(parts, &inline/1) do
      {media_type, bytes} ->
        usage = usage(Map.get(body, "usageMetadata", %{}))

        {:ok,
         %{
           bytes: bytes,
           media_type: media_type,
           response_id: body["responseId"],
           model_version: body["modelVersion"],
           usage: usage,
           cost: Cost.new(:image_output_tokens, usage.image)
         }}

      nil ->
        case candidate["finishReason"] do
          reason when reason in @declining -> {:error, {:declined, reason}}
          reason -> {:error, {:unusable, "the reply carried no image (#{reason || "no reason"})"}}
        end
    end
  end

  defp inline(%{"inlineData" => data}), do: decode(data)
  defp inline(%{"inline_data" => data}), do: decode(data)
  defp inline(_part), do: nil

  defp decode(%{"data" => data} = inline) do
    case Base.decode64(data) do
      {:ok, bytes} -> {inline["mimeType"] || inline["mime_type"], bytes}
      :error -> nil
    end
  end

  defp decode(_inline), do: nil

  defp usage(meta) do
    details = Map.new(meta["candidatesTokensDetails"] || [], &{&1["modality"], &1["tokenCount"]})
    candidates = count(meta["candidatesTokenCount"])

    base = %{input: count(meta["promptTokenCount"]), thoughts: count(meta["thoughtsTokenCount"])}

    if Map.has_key?(details, "IMAGE"),
      do:
        Map.merge(base, %{
          text: count(details["TEXT"]),
          image: count(details["IMAGE"]),
          by_modality?: true
        }),
      else: Map.merge(base, %{text: 0, image: candidates, by_modality?: false})
  end

  defp count(n) when is_integer(n) and n >= 0, do: n
  defp count(_other), do: 0
end
