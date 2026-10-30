defmodule Lagrange.ModelAccess.TranscriptionBindingTest do
  @moduledoc """
  `Lagrange.ModelAccess.Transcription.OpenAI`: transcription is routed to OpenAI,
  and present only with its credential (`model-access/FR-054`, `FR-046`).
  """
  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.Media
  alias Lagrange.ModelAccess.Transcription.OpenAI

  defp key(value),
    do: LagrangeTestKit.Config.with_config(:lagrange_model_access, %{OpenAI => [api_key: value]})

  @tag subject: "Lagrange.ModelAccess.Transcription.OpenAI/routed-present-with-credential"
  test "with a credential, transcription is available through OpenAI" do
    key("sk-test-not-a-credential")

    assert %{available?: true, backend: :media_openai} = Media.availability(:transcription)
    assert {LagrangeMedia.Providers.OpenAI, opts} = Media.provider("openai")
    assert opts[:api_key] == "sk-test-not-a-credential"
  end

  @tag subject: "Lagrange.ModelAccess.Transcription.OpenAI/absent-without-credential"
  test "without a credential, or with an empty one, transcription is absent and says so" do
    for value <- [nil, ""] do
      key(value)

      assert %{available?: false, reason: :unauthenticated} =
               availability = Media.availability(:transcription)

      assert availability.detail == "Transcription is not configured on this deployment."
      refute "transcribe" in Media.tools()
    end
  end
end
