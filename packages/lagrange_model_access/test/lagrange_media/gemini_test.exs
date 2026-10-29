defmodule LagrangeMedia.GeminiTest do
  use ExUnit.Case, async: true

  alias LagrangeMedia.Providers.Gemini

  use LagrangeMedia.ProviderCase, script: LagrangeMedia.Scripts.Gemini

  @tag subject: "LagrangeMedia.Providers.Gemini.submit/2/recorded-reply-reads-as-image"
  test "the recorded reply reads as the image, its usage and its cost" do
    opts = LagrangeMedia.Scripts.Gemini.opts(:complete)

    assert {:ok, {:done, result}} = Gemini.submit(LagrangeMedia.Scripts.Gemini.request(), opts)
    assert result.media_type == "image/png"
    assert result.response_id == "resp-recorded-1"
    assert result.usage == %{input: 400, text: 200, thoughts: 0, image: 1120, by_modality?: true}
    assert result.cost == LagrangeMedia.Cost.new(:image_output_tokens, 1120)
  end

  @tag subject: "LagrangeMedia.Providers.Gemini.submit/2/blocked-prompt-declined"
  test "a blocked prompt is declined, naming the reason" do
    assert {:error, {:declined, "SAFETY"}} =
             Gemini.submit(
               LagrangeMedia.Scripts.Gemini.request(),
               LagrangeMedia.Scripts.Gemini.opts(:fail)
             )
  end

  @tag subject: "LagrangeMedia.Providers.Gemini.submit/2/no-credential-sends-nothing"
  test "no credential is :not_configured, and nothing is sent" do
    Req.Test.stub(Gemini, fn _conn -> flunk("sent without a credential") end)

    assert {:error, :not_configured} =
             Gemini.submit(LagrangeMedia.Scripts.Gemini.request(), api_key: nil)
  end

  @tag subject: "LagrangeMedia.Providers.Gemini.submit/2/unreachable-provider"
  test "an unreachable provider is :unreachable" do
    Req.Test.stub(Gemini, &Req.Test.transport_error(&1, :econnrefused))

    assert {:error, :unreachable} =
             Gemini.submit(LagrangeMedia.Scripts.Gemini.request(),
               api_key: "k",
               req_options: [plug: {Req.Test, Gemini}, retry: false],
               http: &LagrangeMedia.Scripts.Gemini.http/1
             )
  end
end
