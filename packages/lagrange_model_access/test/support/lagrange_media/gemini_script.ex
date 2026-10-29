defmodule LagrangeMedia.Scripts.Gemini do
  @moduledoc "The `LagrangeMedia.ProviderCase` script for `LagrangeMedia.Providers.Gemini`."
  alias LagrangeMedia.Providers.Gemini

  @behaviour LagrangeMedia.ProviderCase

  @fixtures Path.expand("../../fixtures/gemini", __DIR__)

  def provider, do: Gemini
  def at_once?, do: true

  def request,
    do: %{
      modality: :image,
      operation: :generate,
      model: "gemini-nano-banana-2.1",
      prompt: "a lemon tart",
      size: "1K",
      aspect: "1:1"
    }

  def undeclared, do: %{request() | operation: :remove_background}

  def opts(scenario) do
    reply = recorded(if scenario == :fail, do: "blocked", else: "image")
    Req.Test.stub(Gemini, &Req.Test.json(&1, reply))

    [
      api_key: "recorded-key",
      req_options: [plug: {Req.Test, Gemini}, retry: false],
      http: &http/1
    ]
  end

  def http(req_options) do
    case Req.request(req_options) do
      {:ok, %{status: status} = response} when status in 200..299 -> {:ok, response}
      {:ok, %{status: status}} -> {:error, %{status: status}}
      {:error, reason} -> {:error, %{kind: :unreachable, status: nil, reason: reason}}
    end
  end

  def finish(_ref, _outcome), do: :ok
  def webhook(_ref, _kind, _opts), do: {"{}", []}

  defp recorded(name),
    do: @fixtures |> Path.join(name <> ".json") |> File.read!() |> Jason.decode!()
end
