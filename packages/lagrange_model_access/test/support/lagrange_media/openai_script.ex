defmodule LagrangeMedia.Scripts.OpenAI do
  @moduledoc "The `LagrangeMedia.ProviderCase` script for `LagrangeMedia.Providers.OpenAI`."
  alias LagrangeMedia.Providers.OpenAI

  @behaviour LagrangeMedia.ProviderCase

  @fixtures Path.expand("../../fixtures/openai", __DIR__)

  def provider, do: OpenAI
  def at_once?, do: true

  def request,
    do: %{
      modality: :transcription,
      operation: :transcribe,
      audio: "recorded-webm-bytes",
      media_type: "audio/webm;codecs=opus",
      duration: 11.4,
      hint: "Bakery site"
    }

  def undeclared, do: %{request() | operation: :generate}

  def opts(scenario) do
    if scenario == :fail, do: stub(429, "rate_limited"), else: stub(200, "text")

    [
      api_key: "recorded-key",
      req_options: [plug: {Req.Test, OpenAI}, retry: false],
      http: &http/1
    ]
  end

  @doc "Answers every request with `status` and the recorded `name` body."
  def stub(status, name) do
    Req.Test.stub(OpenAI, fn conn ->
      conn |> Plug.Conn.put_status(status) |> Req.Test.json(recorded(name))
    end)
  end

  def http(req_options) do
    case Req.request(req_options) do
      {:ok, %{status: status} = response} when status in 200..299 -> {:ok, response}
      {:ok, %{status: status, body: body}} -> {:error, %{status: status, reason: body}}
      {:error, reason} -> {:error, %{kind: :unreachable, status: nil, reason: reason}}
    end
  end

  def finish(_ref, _outcome), do: :ok
  def webhook(_ref, _kind, _opts), do: {"{}", []}

  defp recorded(name),
    do: @fixtures |> Path.join(name <> ".json") |> File.read!() |> Jason.decode!()
end
