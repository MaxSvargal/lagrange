defmodule LagrangeMedia.FakeTest do
  use ExUnit.Case, async: true

  alias LagrangeMedia.Providers.Fake

  use LagrangeMedia.ProviderCase, script: LagrangeMedia.Scripts.Fake

  @tag subject: "LagrangeMedia.Providers.Fake.submit/2/answered-at-once"
  test "a request answered at once returns its result from submit" do
    assert {:ok, {:done, %{media_type: "image/png", size: 1024}}} =
             Fake.submit(%{modality: :image, operation: :generate, fake: :at_once}, [])
  end

  @tag subject: "LagrangeMedia.Providers.Fake.status/2/transcription-word-timings"
  test "a transcription returns word timings" do
    {:ok, {:job, ref}} =
      Fake.submit(%{modality: :transcription, operation: :transcribe, transcript: "buy now"}, [])

    Fake.complete(ref)

    assert {:ok, {:done, %{words: [%{word: "buy", start: +0.0}, %{word: "now", start: 0.5}]}}} =
             Fake.status(ref, [])
  end

  @tag subject: "LagrangeMedia.Providers.Fake.status/2/timed-out-job-fails"
  test "a timed-out job fails with :timed_out" do
    {:ok, {:job, ref}} = Fake.submit(%{modality: :speech, operation: :generate}, [])
    Fake.time_out(ref)
    assert {:ok, {:failed, :timed_out}} = Fake.status(ref, [])
  end

  @tag subject: "LagrangeMedia.Providers.Fake.fetch_result/2/streams-in-chunks"
  test "a result streams in chunks without being built whole" do
    {:ok, stream} = Fake.fetch_result(%{size: 200_000}, [])
    sizes = Enum.map(stream, &byte_size/1)
    assert Enum.sum(sizes) == 200_000
    assert Enum.max(sizes) <= 64 * 1024
  end
end
