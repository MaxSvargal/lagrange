defmodule LagrangeMedia.Scripts.Fake do
  @moduledoc "The `LagrangeMedia.ProviderCase` script for `LagrangeMedia.Providers.Fake`."
  alias LagrangeMedia.Providers.Fake

  @behaviour LagrangeMedia.ProviderCase

  @secret "fake-webhook-secret"

  def provider, do: Fake
  def at_once?, do: false
  def request, do: %{modality: :video, operation: :generate, prompt: "a lemon tart", size: 4096}
  def undeclared, do: %{modality: :video, operation: :transcribe}
  def opts(_scenario), do: [secret: @secret]

  def finish(ref, :complete), do: Fake.complete(ref)
  def finish(ref, :fail), do: Fake.fail(ref, "the render failed")

  def webhook(ref, :signed, opts), do: Fake.webhook(ref, opts[:secret])
  def webhook(ref, :forged, _opts), do: Fake.webhook(ref, "not-the-secret")
end
