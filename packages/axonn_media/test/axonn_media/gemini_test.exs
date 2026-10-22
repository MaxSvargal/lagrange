defmodule AxonnMedia.GeminiTest do
  use ExUnit.Case, async: true

  alias AxonnMedia.Providers.Gemini

  use AxonnMedia.ProviderCase, script: AxonnMedia.Scripts.Gemini

  test "the recorded reply reads as the image, its usage and its cost" do
    opts = AxonnMedia.Scripts.Gemini.opts(:complete)

    assert {:ok, {:done, result}} = Gemini.submit(AxonnMedia.Scripts.Gemini.request(), opts)
    assert result.media_type == "image/png"
    assert result.response_id == "resp-recorded-1"
    assert result.usage == %{input: 400, text: 200, thoughts: 0, image: 1120, by_modality?: true}
    assert result.cost == AxonnMedia.Cost.new(:image_output_tokens, 1120)
  end

  test "a blocked prompt is declined, naming the reason" do
    assert {:error, {:declined, "SAFETY"}} =
             Gemini.submit(
               AxonnMedia.Scripts.Gemini.request(),
               AxonnMedia.Scripts.Gemini.opts(:fail)
             )
  end

  test "no credential is :not_configured, and nothing is sent" do
    Req.Test.stub(Gemini, fn _conn -> flunk("sent without a credential") end)

    assert {:error, :not_configured} =
             Gemini.submit(AxonnMedia.Scripts.Gemini.request(), api_key: nil)
  end

  test "an unreachable provider is :unreachable" do
    Req.Test.stub(Gemini, &Req.Test.transport_error(&1, :econnrefused))

    assert {:error, :unreachable} =
             Gemini.submit(AxonnMedia.Scripts.Gemini.request(),
               api_key: "k",
               req_options: [plug: {Req.Test, Gemini}, retry: false],
               http: &AxonnMedia.Scripts.Gemini.http/1
             )
  end
end
