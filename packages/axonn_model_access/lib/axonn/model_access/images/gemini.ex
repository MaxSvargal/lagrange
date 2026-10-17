defmodule Axonn.ModelAccess.Images.Gemini do
  @moduledoc """
  The one module that calls Google's Gemini API (`model-access/FR-036`):
  `generateContent` with image output, for one prompt and at most one source
  image. The credential is `config :axonn_model_access, __MODULE__, api_key:`, read once
  at boot.
  """

  require Logger

  @endpoint "https://generativelanguage.googleapis.com/v1beta/models"
  @aspects ~w(1:1 2:3 3:2 3:4 4:3 4:5 5:4 9:16 16:9 21:9)
  @cap 40_000_000
  @declining ~w(SAFETY IMAGE_SAFETY PROHIBITED_CONTENT BLOCKLIST SPII RECITATION IMAGE_PROHIBITED_CONTENT)

  @type request :: %{
          required(:model) => String.t(),
          required(:prompt) => String.t(),
          required(:size) => String.t(),
          required(:aspect) => String.t(),
          optional(:source) => {String.t(), binary()} | nil
        }

  @type usage :: %{
          input: non_neg_integer(),
          text: non_neg_integer(),
          thoughts: non_neg_integer(),
          image: non_neg_integer(),
          by_modality?: boolean()
        }

  @type reply :: %{
          bytes: binary(),
          media_type: String.t(),
          response_id: String.t() | nil,
          model_version: String.t() | nil,
          usage: usage()
        }

  @type error ::
          :not_configured | :unreachable | {:declined, String.t()} | {:unusable, String.t()}

  @doc "The aspect ratios the provider makes."
  @spec aspects() :: [String.t()]
  def aspects, do: @aspects

  @doc "Whether a credential is configured."
  @spec configured?() :: boolean()
  def configured?, do: api_key() not in [nil, ""]

  @doc "Asks for one image."
  @spec generate(request()) :: {:ok, reply()} | {:error, error()}
  def generate(request) do
    case api_key() do
      key when key in [nil, ""] -> {:error, :not_configured}
      key -> request |> post(key) |> read()
    end
  end

  defp post(request, key) do
    [
      url: "#{@endpoint}/#{request.model}:generateContent",
      method: :post,
      json: body(request),
      headers: [{"x-goog-api-key", key}],
      receive_timeout: 120_000
    ]
    |> Keyword.merge(Keyword.get(config(), :req_options, []))
    |> then(&Axonn.Http.request(:image_generation, &1, cap: @cap))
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

  defp read({:error, %{status: status}}) when status == 429 or status >= 500,
    do: {:error, :unreachable}

  defp read({:error, %{kind: :unreachable} = error}) do
    Logger.warning("image generation: provider #{Axonn.Http.describe(error)}")
    {:error, :unreachable}
  end

  defp read({:error, %{status: status} = error}) do
    Logger.warning("image generation: provider answered #{Axonn.Http.describe(error)}")
    {:error, {:unusable, "the provider refused the request (HTTP #{status})"}}
  end

  defp reply(%{"promptFeedback" => %{"blockReason" => reason}}) when is_binary(reason),
    do: {:error, {:declined, reason}}

  defp reply(body) do
    candidate = body |> Map.get("candidates", []) |> List.first() || %{}
    parts = get_in(candidate, ["content", "parts"]) || []

    case Enum.find_value(parts, &inline/1) do
      {media_type, bytes} ->
        {:ok,
         %{
           bytes: bytes,
           media_type: media_type,
           response_id: body["responseId"],
           model_version: body["modelVersion"],
           usage: usage(Map.get(body, "usageMetadata", %{}))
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

  defp api_key, do: Keyword.get(config(), :api_key)
  defp config, do: Axonn.ModelAccess.Config.of(__MODULE__)
end
