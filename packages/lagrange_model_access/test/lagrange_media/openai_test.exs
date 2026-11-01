defmodule LagrangeMedia.OpenAITest do
  use ExUnit.Case, async: true

  alias LagrangeMedia.Providers.OpenAI
  alias LagrangeMedia.Scripts.OpenAI, as: Script

  use LagrangeMedia.ProviderCase, script: Script

  @tag subject: [
         "LagrangeMedia.Providers.OpenAI.submit/2/recorded-reply-reads-as-text",
         "model-access/FR-056/S1"
       ]
  test "the recorded reply reads as the text, no word timings, and the audio seconds" do
    assert {:ok, {:done, result}} = OpenAI.submit(Script.request(), Script.opts(:complete))

    assert result == %{
             media_type: "text/plain",
             text: "Add a pricing section with three tiers and a monthly toggle.",
             words: [],
             cost: LagrangeMedia.Cost.new(:audio_second, 12)
           }

    assert OpenAI.estimate(Script.request(), []) == {:ok, result.cost}
  end

  @tag subject: [
         "LagrangeMedia.Providers.OpenAI.submit/2/clip-sent-as-recorded",
         "model-access/FR-056/S2"
       ]
  test "the clip is sent as recorded, with the model, the hint as prompt and json" do
    test = self()
    opts = Keyword.put(Script.opts(:complete), :model, "gpt-transcribe")

    Req.Test.stub(OpenAI, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(test, {:sent, Plug.Conn.get_req_header(conn, "content-type"), body})
      Req.Test.json(conn, %{"text" => "ok"})
    end)

    request = %{Script.request() | media_type: "audio/mp4", audio: "recorded-mp4-bytes"}
    assert {:ok, {:done, %{text: "ok"}}} = OpenAI.submit(request, opts)

    assert_received {:sent, ["multipart/form-data" <> _], body}
    assert body =~ ~s(filename="audio.mp4")
    assert body =~ "content-type: audio/mp4"
    assert body =~ "recorded-mp4-bytes"
    assert body =~ "gpt-transcribe"
    assert body =~ "Bakery site"
    assert body =~ ~s(name="response_format"\r\n\r\njson)
  end

  @tag subject: [
         "LagrangeMedia.Providers.OpenAI.submit/2/each-refusal-own-outcome",
         "model-access/FR-056/S3"
       ]
  test "each refusal is its own outcome" do
    opts = Script.opts(:complete)

    for {status, name, outcome} <- [
          {401, "unauthorized", :unauthenticated},
          {413, "too_large", :too_large},
          {429, "rate_limited", :rate_limited},
          {429, "insufficient_quota", :out_of_credit}
        ] do
      Script.stub(status, name)
      assert OpenAI.submit(Script.request(), opts) == {:error, outcome}
    end
  end

  @tag subject: [
         "LagrangeMedia.Providers.OpenAI.submit/2/unreachable-provider",
         "model-access/FR-056/S3"
       ]
  test "an unreachable provider is :unreachable" do
    opts = Script.opts(:complete)
    Req.Test.stub(OpenAI, &Req.Test.transport_error(&1, :econnrefused))

    assert {:error, :unreachable} = OpenAI.submit(Script.request(), opts)
  end

  @tag subject: "LagrangeMedia.Providers.OpenAI.submit/2/no-credential-sends-nothing"
  test "no credential is :not_configured, and nothing is sent" do
    Req.Test.stub(OpenAI, fn _conn -> flunk("sent without a credential") end)

    for key <- [nil, ""] do
      assert {:error, :not_configured} = OpenAI.submit(Script.request(), api_key: key)
    end
  end
end
